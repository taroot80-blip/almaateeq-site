package main

import (
	"crypto/tls"
	"encoding/json"
	"io"
	"math"
	"net/http"
	"os"
	"regexp"
	"strconv"
	"strings"
	"time"
)

var scanClient = &http.Client{Timeout: 2 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	Transport: &http.Transport{DisableKeepAlives: true, TLSClientConfig: &tls.Config{InsecureSkipVerify: true, MinVersion: tls.VersionTLS10}}} // finding only: no password is ever sent on it

var (
	ownRe  = regexp.MustCompile(`^/api/(find|pick|autoopen|team|team/card|members/delete|quit|import)$`)
	pinRe  = regexp.MustCompile(`^\d{6,10}$`)
	dateRe = regexp.MustCompile(`^\d{4}-\d\d-\d\d$`)
)

func send(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(code)
	json.NewEncoder(w).Encode(v)
}
func handle(w http.ResponseWriter, q *http.Request) {
	p, post := q.URL.Path, q.Method != "GET"
	self := "localhost:" + Port
	// only this program's own page may give orders (another website open in the browser may not)
	if o := q.Header.Get("Origin"); q.Host != self || (post && o != "" && o != "http://"+self) {
		send(w, 403, M{"error": "not allowed"})
		return
	}
	if p == "/" {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-store")
		w.Write(page)
		return
	}
	raw, _ := io.ReadAll(io.LimitReader(q.Body, 20<<20))
	mu.Lock()
	defer mu.Unlock()
	code, out := 200, any(M{"ok": true})
	e := try(func() {
		var any_ any
		if len(raw) > 0 {
			var e error
			any_, e = parse(raw)
			must(e)
		}
		b := obj(any_)
		if b == nil {
			b = M{}
		}
		switch p {
		case "/api/me", "/api/login", "/api/logout", "/api/pins":
		default:
			role := whoIs(q)
			if role == "" {
				code, out = 401, M{"error": "locked"}
				return
			}
			own := ownRe.MatchString(p) || post && (p == "/api/config" || p == "/api/net") ||
				(p == "/api/face" || p == "/api/finger" || p == "/api/consent") && num(b["id"]) > 900000 ||
				p == "/api/members/save" && str(b["status"]) == "cancelled"
			if own && role != "owner" {
				code, out = 403, M{"error": "owner only"}
				return
			}
		}
		code, out = route(p, post, q, b, any_)
	})
	if e != nil {
		Log("Error on %s: %v", p, e)
		code, out = 500, M{"error": e.Error()}
	}
	send(w, code, out)
}
func route(p string, post bool, q *http.Request, b M, rawBody any) (int, any) {
	id, ok := str(b["id"]), M{"ok": true}
	switch p {
	case "/api/me":
		return 200, M{"pins": cfg.PinOwner != "", "role": whoIs(q), "version": Version}
	case "/api/logout":
		delete(sessions, q.Header.Get("X-Glow"))
		return 200, ok
	case "/api/pins":
		if cloudOn() {
			pullPins()
		}
		return 200, M{"pins": cfg.PinOwner != ""}
	case "/api/login":
		if s := math.Ceil(time.Until(pinUntil).Seconds()); s > 0 {
			return 429, M{"error": "wait", "wait": s}
		}
		pin, r := str(b["pin"]), ""
		if pinRe.MatchString(pin) {
			if cfg.PinOwner != "" && testPin(pin, cfg.PinOwner) {
				r = "owner"
			} else if cfg.PinStaff != "" && testPin(pin, cfg.PinStaff) {
				r = "staff"
			}
		}
		if r == "" {
			pinBad++
			if pinBad >= 5 {
				pinUntil = time.Now().Add(time.Duration(math.Min(900, 30*math.Pow(2, float64(pinBad-5)))) * time.Second)
			}
			Log("Wrong secret number (%d)", pinBad)
			return 403, M{"error": "wrong"}
		}
		pinBad = 0
		k := randHex(32)
		sessions[k] = &sess{r, time.Now().Add(20 * time.Minute)}
		Log("Opened with the %s number", r)
		return 200, M{"role": r, "key": k}
	case "/api/config":
		if post {
			ip := strings.TrimSpace(str(b["ip"]))
			for _, s := range []string{"http://", "https://"} {
				ip = strings.TrimPrefix(ip, s)
			}
			ip = strings.TrimRight(ip, "/")
			if !regexp.MustCompile(`^[A-Za-z0-9.-]+(:\d+)?$`).MatchString(ip) {
				fail("عنوان الجهاز غير صحيح")
			}
			if ip != cfg.IP { // another terminal was written by hand
				cfg.Serial, cfg.Mac, cfg.Model, cfg.MD5, cfg.LockTill = "", "", "", false, 0
			}
			cfg.IP, cfg.User, cfg.Door = ip, strings.TrimSpace(str(b["user"])), max(1, num(b["door"]))
			cfg.Probed, cfg.CertFP = false, ""
			if s := str(b["pass"]); s != "" {
				setSecret("terminal", s)
				pass, cfg.HasPass = s, true
			}
			if v, has := b["cloudUrl"]; has && v != nil {
				u := strings.TrimSpace(str(v))
				if u != "" && !strings.HasPrefix(u, "https://") && !strings.HasPrefix(u, "http://localhost") {
					fail("رابط المشروع يبدأ بـ https://")
				}
				cfg.CloudURL = u
			}
			if s := strings.TrimSpace(str(b["cloudKey"])); s != "" {
				cfg.CloudKey = s
			}
			if s := strings.TrimSpace(str(b["token"])); s != "" {
				setSecret("token", s)
				token, cfg.HasToken = s, true
			}
			cfg.Refused = ""
			saveCfg()
			offUntil = time.Time{}
			Log("Settings saved (terminal %s)", cfg.IP)
		}
		return 200, M{"ip": cfg.IP, "user": cfg.User, "door": cfg.Door, "https": cfg.HTTPS, "hasPass": cfg.HasPass, "cloudUrl": cfg.CloudURL, "hasKey": cfg.CloudKey != "", "hasToken": cfg.HasToken, "cloud": cloudOn()}
	case "/api/device":
		x := isapiXML("GET", "/ISAPI/System/deviceInfo", "")
		sn, mc, md := tag(x, "serialNumber"), cleanMac(tag(x, "macAddress")), tag(x, "model")
		if sn != "" && sn != cfg.Serial || mc != "" && mc != cfg.Mac {
			cfg.Serial, cfg.Mac, cfg.Model = sn, mc, md
			saveCfg()
		}
		return 200, M{"ok": true, "model": md, "name": tag(x, "deviceName"), "serial": sn, "firmware": tag(x, "firmwareVersion")}
	case "/api/diag":
		return 200, diag()
	case "/api/members":
		l := members()
		if l == nil {
			l = []M{}
		}
		for _, m := range l {
			m["allowed"] = allowed(m)
		}
		return 200, l
	case "/api/members/save":
		delete(b, "allowed")
		if c := strings.TrimSpace(str(b["card"])); c != "" {
			b["card"] = c
			noDup(c, id)
		}
		day(b["start"])
		day(b["end"])
		if cloudOn() {
			id = str(rpc("gate_save_member", M{"m": b}))
		}
		l := members()
		if id == "" {
			id = nextID(l)
		}
		b["id"] = id
		var keep []M
		for _, m := range l {
			if str(m["id"]) != id {
				keep = append(keep, m)
			} else if c := str(m["card"]); c != "" && c != str(b["card"]) {
				if e := try(func() { removeCard(c) }); e != nil {
					Log("Old card not removed: %v", e)
				}
			}
		}
		saveList("members.json", append(keep, b))
		msg := "saved+device"
		if e := try(func() { pushMember(b) }); e != nil {
			msg = "saved locally; terminal: " + e.Error()
		}
		Log("Member %s [%s] %s", id, str(b["status"]), msg)
		return 200, M{"ok": true, "id": id, "msg": msg}
	case "/api/members/delete":
		if cloudOn() {
			rpc("gate_delete_member", M{"mid": num(id)})
		}
		var keep []M
		for _, m := range members() {
			if str(m["id"]) != id {
				keep = append(keep, m)
			}
		}
		saveList("members.json", keep)
		if e := try(func() { removeFromDevice(id) }); e != nil {
			Log("Not removed from the terminal: %v", e)
		}
		Log("Member %s deleted", id)
		return 200, ok
	case "/api/access":
		i := q.URL.Query().Get("id")
		if a := getAccess([]string{i}); len(a) > 0 {
			return 200, a[0]
		}
		return 200, M{"id": i, "face": 0, "fp": 0, "card": 0}
	case "/api/card":
		return 200, M{"card": readCard()}
	case "/api/finger":
		n := num(b["n"])
		if n < 1 || n > 10 {
			fail("Finger number must be 1 to 10")
		}
		m := find(everyone(), id)
		if m == nil {
			fail("Member not found")
		}
		if truth(b["remove"]) {
			removeFinger(id, n)
		} else {
			addFinger(m, n)
		}
		Log("Finger %d of %s, removed: %v", n, id, truth(b["remove"]))
		access(id)
		return 200, ok
	case "/api/consent":
		linked()
		r := rpc("gate_consent", M{"mid": num(id), "send": truth(b["send"])})
		return 200, r
	case "/api/team":
		linked()
		d1, d2 := q.URL.Query().Get("d1"), q.URL.Query().Get("d2")
		if !dateRe.MatchString(d1) || !dateRe.MatchString(d2) {
			fail("Bad dates")
		}
		try(pushEntries)
		try(pullTeam)
		r := obj(rpc("gate_team", M{"d1": d1, "d2": d2}))
		if r == nil {
			r = M{}
		}
		r["clock"] = clockGap()
		return 200, r
	case "/api/team/card":
		c := strings.TrimSpace(str(b["card"]))
		if find(team(), id) == nil {
			fail("Member not found")
		}
		if c != "" {
			noDup(c, id)
		}
		rpc("gate_team_card", M{"tid": num(id), "card": c})
		pullTeam()
		if t := find(team(), id); t != nil {
			pushMember(t)
		}
		access(id)
		Log("Card of %s saved", id)
		return 200, ok
	case "/api/face":
		uploadFace(id, b64(str(b["jpg"])))
		Log("Face uploaded for %s", id)
		access(id)
		return 200, ok
	case "/api/door":
		if !post {
			return 405, M{"error": "not allowed"}
		}
		c := str(b["cmd"])
		if c == "" {
			c = "open"
		}
		if !regexp.MustCompile(`^[A-Za-z]+$`).MatchString(c) {
			fail("Unknown door command")
		}
		isapiXML("PUT", AC+"RemoteControl/door/"+strconv.Itoa(cfg.Door), "<RemoteControlDoor><cmd>"+c+"</cmd></RemoteControlDoor>")
		Log("Door command: %s", c)
		return 200, ok
	case "/api/net":
		if post {
			if v, has := b["auto"].(bool); has {
				cfg.Auto = v
			}
			if m := str(b["mode"]); m == "auto" || m == "lan" || m == "wifi" {
				cfg.Mode = m
			}
			saveCfg()
			findNext, findWait = time.Time{}, 60*time.Second
		}
		return 200, netInfo()
	case "/api/find":
		c := autoConnect(true)
		i := netInfo()
		i["connected"], i["found"] = c, found
		return 200, i
	case "/api/pick":
		for _, x := range found {
			if x["ip"] == str(b["ip"]) {
				cfg.Serial, cfg.Mac, cfg.Model, cfg.CertFP = "", "", "", ""
				cfg.MD5, cfg.Refused, cfg.LockTill = false, "", 0
				cfg.Probed = false
				useTerminal(x)
				saveCfg()
				return 200, netInfo()
			}
		}
		fail("Search again")
	case "/api/autoopen":
		old := cfg.AutoOpen
		offUntil = time.Time{}
		isapiXML("GET", "/ISAPI/System/deviceInfo", "")
		cfg.AutoOpen = truth(b["on"])
		r := syncAll()
		bad := r["failed"].([]string)
		if len(bad) > 0 && r["ok"] == 0 {
			cfg.AutoOpen = old
			fail("Nothing was changed. %s", bad[0])
		}
		saveCfg()
		Log("Automatic opening: %v", cfg.AutoOpen)
		// members with an active membership and no face, finger or card yet: the door cannot know them
		var act []M
		var ids []string
		for _, m := range members() {
			if allowed(m) {
				act = append(act, m)
				ids = append(ids, str(m["id"]))
			}
		}
		none := []string{}
		if cfg.AutoOpen && len(act) > 0 {
			try(func() {
				h := map[string]int{}
				for _, x := range getAccess(ids) {
					h[str(x["id"])] = num(x["face"]) + num(x["fp"]) + num(x["card"])
				}
				for _, m := range act {
					if h[str(m["id"])] == 0 {
						none = append(none, str(m["name"]))
					}
				}
			})
		}
		return 200, M{"ok": true, "open": cfg.AutoOpen, "active": len(act), "none": none, "failed": bad}
	case "/api/sync":
		if cloudOn() {
			return 200, cloudCycle()
		}
		return 200, syncAll()
	case "/api/events":
		e := getEvents(now().AddDate(0, 0, -1))
		return 200, e[max(0, len(e)-300):]
	case "/api/update": // on the Mac a new version comes as a new installer
		if post {
			fail("تحديث نسخة الماك يكون بملف تنصيب جديد")
		}
		return 200, M{"version": Version, "latest": "", "available": false, "notes": "", "notesEn": ""}
	case "/api/import":
		l, n := members(), 0
		for _, v := range arr(rawBody) {
			m := obj(v)
			if m == nil {
				continue
			}
			var keep []M
			for _, o := range l {
				if str(o["phone"]) != "" && str(o["phone"]) == str(m["phone"]) {
					m["id"] = str(o["id"])
				} else {
					keep = append(keep, o)
				}
			}
			if str(m["id"]) == "" {
				m["id"] = nextID(l)
			}
			l = append(keep, m)
			n++
		}
		saveList("members.json", l)
		return 200, M{"ok": true, "n": n}
	case "/api/quit":
		if !post {
			return 405, M{"error": "not allowed"}
		}
		Log("Stopped from the page")
		time.AfterFunc(700*time.Millisecond, func() { os.Exit(0) })
		return 200, ok
	}
	return 404, M{"error": "not found"}
}
func linked() {
	if !cloudOn() {
		fail("The program is not linked to the website")
	}
}
func access(id string) {
	if e := try(func() { pushAccess([]string{id}) }); e != nil {
		Log("Entry methods upload failed: %v", e)
	}
}
func noDup(card, id string) {
	for _, m := range everyone() {
		if str(m["card"]) == card && str(m["id"]) != id {
			fail("This card belongs to: %s", str(m["name"]))
		}
	}
}
func nextID(l []M) string {
	n := 1000
	for _, m := range l {
		n = max(n, num(m["id"]))
	}
	return strconv.Itoa(n + 1)
}

// One look at everything the gate needs. It opens nothing, changes nothing, and never repeats a refused password
func diag() M {
	l := []M{}
	add := func(k string, st string, d string) { l = append(l, M{"k": k, "st": st, "d": d}) }
	n := netInfo()
	if n["via"] == "" {
		add("net", "bad", cfg.IP)
	} else {
		add("net", "ok", cfg.IP)
	}
	offUntil = time.Time{}
	st, _, _, e := reach("http")
	if e != nil {
		st, _, _, e = reach("https")
	}
	if e != nil {
		add("reach", "bad", "")
	} else if st != 401 {
		add("reach", "bad", "HTTP "+strconv.Itoa(st))
	} else {
		add("reach", "ok", "")
	}
	in := false
	if e != nil {
		add("login", "skip", "")
	} else if pass == "" {
		add("login", "bad", "اكتبي كلمة سر جهاز البصمة في الإعدادات")
	} else if er := try(func() {
		x := isapiXML("GET", "/ISAPI/System/deviceInfo", "")
		add("login", "ok", tag(x, "model")+" · "+tag(x, "firmwareVersion"))
		in = true
	}); er != nil {
		add("login", "bad", er.Error())
	}
	if in {
		if m := clockGap(); m > 2 || m < -2 {
			add("clock", "bad", strconv.Itoa(max(m, -m)))
		} else {
			add("clock", "ok", "")
		}
	} else {
		add("clock", "skip", "")
	}
	if !cloudOn() {
		add("site", "bad", "")
	} else if er := try(func() { pullPins() }); er != nil {
		add("site", "bad", er.Error())
	} else {
		add("site", "ok", "")
	}
	if cfg.AutoOpen {
		add("auto", "ok", "")
	} else {
		add("auto", "bad", "")
	}
	Log("Check: %v", l)
	return M{"list": l, "version": Version}
}
