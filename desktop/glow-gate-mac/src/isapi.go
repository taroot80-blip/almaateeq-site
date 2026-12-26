package main

import (
	"bytes"
	"crypto/md5"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"hash"
	"io"
	"net"
	"net/http"
	"regexp"
	"strings"
	"time"
)

var (
	offUntil  time.Time
	needFind  bool
	isapiWait = 15 * time.Second
	errAuth   = errors.New("اسم مستخدم جهاز البصمة أو كلمة سره غير صحيحة")
	errCert   = errors.New("تغيّرت شهادة جهاز البصمة. إن كان الجهاز نفسه، فاحفظي الإعدادات من جديد")
)

func randHex(n int) string { b := make([]byte, n); rand.Read(b); return hex.EncodeToString(b) }

// The terminal signs its own certificate. The first one seen is remembered, and any other is refused later
func client(wait time.Duration) *http.Client {
	return &http.Client{Timeout: wait, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
		Transport: &http.Transport{Proxy: nil, DisableKeepAlives: true, DialContext: (&net.Dialer{Timeout: 2500 * time.Millisecond}).DialContext,
			TLSClientConfig: &tls.Config{InsecureSkipVerify: true, MinVersion: tls.VersionTLS10, VerifyPeerCertificate: func(raw [][]byte, _ [][]*x509.Certificate) error {
				if len(raw) == 0 {
					return errCert
				}
				s := sha256.Sum256(raw[0])
				fp := hex.EncodeToString(s[:])
				if cfg.CertFP == "" {
					cfg.CertFP = fp
				} else if cfg.CertFP != fp {
					return errCert
				}
				return nil
			}}}}
}
func base() string {
	if cfg.HTTPS {
		return "https://" + cfg.IP
	}
	return "http://" + cfg.IP
}
func reach(scheme string) (status int, auth string, loc string, err error) {
	r, e := client(4 * time.Second).Get(scheme + "://" + cfg.IP + "/ISAPI/System/deviceInfo")
	if e != nil {
		return 0, "", "", e
	}
	r.Body.Close()
	return r.StatusCode, strings.Join(r.Header.Values("WWW-Authenticate"), "\n"), r.Header.Get("Location"), nil
}

// Which way the terminal speaks: http, or https when it closes http or sends http visitors there
func probe() {
	st, auth, loc, e := reach("http")
	if e == nil && st == 401 && strings.Contains(auth, "Digest") {
		cfg.HTTPS, cfg.Probed = false, true
		saveCfg()
		return
	}
	e1 := e
	if e != nil || strings.HasPrefix(strings.ToLower(loc), "https:") || st >= 300 {
		st2, auth2, _, e2 := reach("https")
		if e2 == nil && st2 == 401 && strings.Contains(auth2, "Digest") {
			cfg.HTTPS, cfg.Probed = true, true
			saveCfg()
			Log("The terminal uses https")
			return
		}
		if errors.Is(e2, errCert) {
			fail("%w", errCert)
		}
		if e1 != nil && e2 != nil {
			offline(e1)
		}
		fail("العنوان %s يجيب، لكنه لا يستجيب كجهاز بصمة (HTTP %d / %d)", cfg.IP, st, st2)
	}
	fail("العنوان %s يجيب، لكنه لا يستجيب كجهاز بصمة (HTTP %d)", cfg.IP, st)
}
func offline(e error) {
	offUntil = time.Now().Add(20 * time.Second)
	needFind = true
	Log("Terminal %s: %v", cfg.IP, e)
	fail("Cannot reach the terminal at %s", cfg.IP)
}
func ready() {
	if time.Now().Before(offUntil) {
		fail("Cannot reach the terminal at %s", cfg.IP)
	}
	if m := lockMsg(); m != "" {
		fail("%s", m)
	}
	if cfg.Refused != "" {
		fail("%s", cfg.Refused) // a wrong password is not tried again and again, or the terminal locks itself
	}
	if !cfg.Probed {
		probe()
	}
}

func lockMsg() string {
	if left := cfg.LockTill - time.Now().Unix(); left > 0 {
		return fmt.Sprintf("أقفل جهاز البصمة الدخول مؤقتًا بسبب محاولات خاطئة. ينتهي القفل بعد %d دقيقة", (left+59)/60)
	}
	return ""
}

var numRe = regexp.MustCompile(`(?i)["<](retryLoginTime|unlockTime|lockStatus)["]?\s*[>:]\s*"?(\w+)`)

// What the terminal says when it refuses: tries left (-1: it did not say), and how long it is locked
func refusal(t []byte) (left, lock int) {
	left = -1
	locked, wait := false, 0
	for _, m := range numRe.FindAllStringSubmatch(string(t), -1) {
		n := 0
		fmt.Sscan(m[2], &n)
		switch strings.ToLower(m[1]) {
		case "retrylogintime":
			left = n
		case "unlocktime":
			wait = n
		case "lockstatus":
			locked = strings.EqualFold(m[2], "lock") || strings.EqualFold(m[2], "locked")
		}
	}
	if locked || left == 0 && wait > 0 {
		if wait <= 0 || wait > 86400 {
			wait = 1800
		}
		return 0, wait
	}
	return left, 0
}

var kv = regexp.MustCompile(`(\w+)\s*=\s*(?:"([^"]*)"|([^\s,]+))`)

func digest(method, uri string, heads []string) string {
	best, alg := M{}, ""
	for _, h := range heads {
		if !strings.HasPrefix(strings.ToLower(h), "digest") {
			continue
		}
		c := M{}
		for _, m := range kv.FindAllStringSubmatch(h[6:], -1) {
			c[strings.ToLower(m[1])] = m[2] + m[3]
		}
		a := strings.ToUpper(str(c["algorithm"]))
		if (a == "" || a == "MD5" || a == "SHA-256" && !cfg.MD5) && (len(best) == 0 || a == "SHA-256") {
			best, alg = c, a
		}
	}
	if len(best) == 0 {
		return ""
	}
	H := func(s string) string {
		var h hash.Hash = md5.New()
		if alg == "SHA-256" {
			h = sha256.New()
		}
		h.Write([]byte(s))
		return hex.EncodeToString(h.Sum(nil))
	}
	realm, nonce := str(best["realm"]), str(best["nonce"])
	a1, a2 := H(cfg.User+":"+realm+":"+pass), H(method+":"+uri)
	o := fmt.Sprintf(`Digest username="%s", realm="%s", nonce="%s", uri="%s"`, strings.NewReplacer(`\`, `\\`, `"`, `\"`).Replace(cfg.User), realm, nonce, uri)
	if q := str(best["qop"]); q != "" {
		cn := randHex(8)
		o += fmt.Sprintf(`, qop=auth, nc=00000001, cnonce="%s", response="%s"`, cn, H(a1+":"+nonce+":00000001:"+cn+":auth:"+a2))
	} else {
		o += fmt.Sprintf(`, response="%s"`, H(a1+":"+nonce+":"+a2))
	}
	if alg != "" {
		o += ", algorithm=" + alg
	}
	if op := str(best["opaque"]); op != "" {
		o += fmt.Sprintf(`, opaque="%s"`, op)
	}
	return o
}
func isapi(method, path string, body []byte, ctype string) []byte {
	ready()
	do := func(auth string, b []byte) (*http.Response, []byte) {
		q, e := http.NewRequest(method, base()+path, bytes.NewReader(b))
		must(e)
		if b != nil {
			q.Header.Set("Content-Type", ctype)
		}
		if auth != "" {
			q.Header.Set("Authorization", auth)
		}
		r, e := client(isapiWait).Do(q)
		if errors.Is(e, errCert) {
			fail("%w", errCert)
		}
		if e != nil {
			var ne net.Error
			if auth != "" && errors.As(e, &ne) && ne.Timeout() {
				fail("انتهى الوقت قبل أن يجيب جهاز البصمة")
			}
			cfg.Probed = false // perhaps http was closed meanwhile: look again next time
			offline(e)
		}
		t, _ := io.ReadAll(io.LimitReader(r.Body, 32<<20))
		r.Body.Close()
		return r, t
	}
	r, t := do("", nil) // asks first without the order itself, only to receive the terminal's challenge
	if r.StatusCode == 401 {
		if pass == "" {
			fail("اكتبي كلمة سر جهاز البصمة في الإعدادات")
		}
		u := path
		heads := r.Header.Values("WWW-Authenticate")
		a := digest(method, u, heads)
		if a == "" {
			fail("جهاز البصمة لا يقبل طريقة الدخول الآمنة (Digest)")
		}
		r, t = do(a, body)
		if r.StatusCode == 401 {
			left, lock := refusal(t)
			// A terminal never reached before may offer SHA-256 and still accept MD5 only: one more try, if it allows enough of them
			if lock == 0 && (left < 0 || left > 2) && !cfg.MD5 && cfg.Serial == "" && strings.Contains(a, "SHA-256") {
				cfg.MD5 = true
				if b := digest(method, u, heads); b != "" {
					if r, t = do(b, body); r.StatusCode != 401 {
						Log("The terminal accepts MD5 only")
						saveCfg()
					} else {
						left, lock = refusal(t)
					}
				}
				if r.StatusCode == 401 {
					cfg.MD5 = false
				}
			}
			if r.StatusCode == 401 {
				cfg.Refused = errAuth.Error()
				if left > 0 {
					cfg.Refused += fmt.Sprintf(". بقي %d من المحاولات قبل أن يقفل الجهاز الدخول", left)
				}
				if lock > 0 {
					cfg.LockTill = time.Now().Unix() + int64(lock)
				}
				saveCfg()
				Log("The terminal refused the user name or password (tries left %d, locked %d s); not trying again until the settings are saved", left, lock)
				if m := lockMsg(); m != "" {
					fail("%s", m)
				}
				fail("%s", cfg.Refused)
			}
		}
	} else if r.StatusCode >= 300 {
		cfg.Probed = false
	} else {
		fail("العنوان %s لا يستجيب كجهاز بصمة", cfg.IP)
	}
	if r.StatusCode >= 300 {
		fail("HTTP %d: %s", r.StatusCode, t)
	}
	return t
}
func isapiJSON(method, path string, body any) M {
	var b []byte
	if body != nil {
		b, _ = json.Marshal(body)
	}
	v, _ := parse(isapi(method, path, b, "application/json"))
	return obj(v)
}
func isapiXML(method, path, x string) string {
	var b []byte
	if x != "" {
		b = []byte(x)
	}
	return string(isapi(method, path, b, "application/xml"))
}
func tag(x, k string) string {
	m := regexp.MustCompile(`<` + k + `(?:\s[^>]*)?>([^<]*)</` + k + `>`).FindStringSubmatch(x)
	if m == nil {
		return ""
	}
	return strings.TrimSpace(strings.NewReplacer("&lt;", "<", "&gt;", ">", "&quot;", `"`, "&apos;", "'", "&amp;", "&").Replace(m[1]))
}
