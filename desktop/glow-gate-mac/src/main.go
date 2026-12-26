// Glow Gate for macOS: the same local page and the same orders as the Windows program (GlowGate.ps1 1.8)
package main

import (
	_ "embed"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

//go:embed ui.html
var page []byte

const Version = "1.8.2-mac"
const Port = "8787"

type M = map[string]any

var (
	mu   sync.Mutex // one order at a time, like the Windows program
	dir  string
	riy  = time.FixedZone("+03", 3*3600)
	logF *os.File
)

func now() time.Time { return time.Now().In(riy) }
func Log(f string, a ...any) {
	l := now().Format("2006-01-02 15:04:05") + "  " + fmt.Sprintf(f, a...)
	fmt.Println(l)
	if logF != nil {
		fmt.Fprintln(logF, l)
	}
}
func str(v any) string {
	switch x := v.(type) {
	case nil:
		return ""
	case string:
		return x
	case json.Number:
		return x.String()
	case float64:
		return strconv.FormatFloat(x, 'f', -1, 64)
	case bool:
		return strconv.FormatBool(x)
	}
	return fmt.Sprint(v)
}
func num(v any) int    { n, _ := strconv.Atoi(str(v)); return n }
func truth(v any) bool { b, _ := v.(bool); return b }
func obj(v any) M      { m, _ := v.(M); return m }
func arr(v any) []any  { a, _ := v.([]any); return a }
func parse(b []byte) (any, error) {
	d := json.NewDecoder(strings.NewReader(strings.TrimPrefix(string(b), "\ufeff")))
	d.UseNumber()
	var v any
	err := d.Decode(&v)
	return v, err
}
func must(e error) {
	if e != nil {
		panic(e)
	}
}
func fail(f string, a ...any) { panic(fmt.Errorf(f, a...)) }

// runs f and turns a panic with an error into that error
func try(f func()) (err error) {
	defer func() {
		if r := recover(); r != nil {
			if e, ok := r.(error); ok {
				err = e
			} else {
				err = fmt.Errorf("%v", r)
			}
		}
	}()
	f()
	return
}
func writeFile(name string, b []byte) {
	p := filepath.Join(dir, name)
	must(os.WriteFile(p+".tmp", b, 0600))
	must(os.Rename(p+".tmp", p))
}
func running() bool {
	c := http.Client{Timeout: 1500 * time.Millisecond}
	r, e := c.Get("http://localhost:" + Port + "/api/me")
	if e != nil {
		return false
	}
	defer r.Body.Close()
	b, _ := io.ReadAll(io.LimitReader(r.Body, 4096))
	return strings.Contains(string(b), `"pins"`)
}
func openPage() {
	if os.Getenv("GLOWGATE_QUIET") != "" {
		return
	}
	u := "http://localhost:" + Port
	if exec.Command("/usr/bin/open", "-a", "Google Chrome", u).Run() != nil {
		exec.Command("/usr/bin/open", u).Run()
	}
}
func alert(t string) {
	if os.Getenv("GLOWGATE_QUIET") == "" {
		exec.Command("/usr/bin/osascript", "-e", `display alert "Glow Gate" message "`+t+`"`).Run()
	}
}

func main() {
	dir = os.Getenv("GLOWGATE_DIR")
	if dir == "" {
		h, e := os.UserHomeDir()
		must(e)
		dir = filepath.Join(h, "Library", "Application Support", "GlowGate")
	}
	must(os.MkdirAll(dir, 0700))
	if len(os.Args) > 1 && os.Args[1] == "--serve" {
		serve()
		return
	}
	// the icon: start the program in the background once, then show its page
	if !running() {
		self, e := os.Executable()
		must(e)
		c := exec.Command(self, "--serve")
		c.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
		must(c.Start())
		up := false
		for i := 0; i < 40 && !up; i++ {
			time.Sleep(250 * time.Millisecond)
			up = running()
		}
		if !up {
			alert("تعذّر تشغيل البرنامج. قد يستعمل برنامج آخر المنفذ 8787.")
			os.Exit(1)
		}
	}
	openPage()
}

func serve() {
	p := filepath.Join(dir, "gate-log.txt")
	if s, e := os.Stat(p); e == nil && s.Size() > 2<<20 {
		os.Rename(p, p+".old")
	}
	logF, _ = os.OpenFile(p, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0600)
	loadCfg()
	l4, e := net.Listen("tcp4", "127.0.0.1:"+Port)
	if e != nil {
		Log("Cannot start: %v", e)
		os.Exit(1)
	}
	srv := &http.Server{Handler: http.HandlerFunc(handle), ReadHeaderTimeout: 10 * time.Second}
	if l6, e := net.Listen("tcp6", "[::1]:"+Port); e == nil {
		go srv.Serve(l6)
	}
	Log("Glow Gate %s is running: http://localhost:%s", Version, Port)
	go background()
	srv.Serve(l4)
}

func background() {
	last := time.Now()
	for {
		time.Sleep(time.Second)
		mu.Lock()
		if e := try(autoTick); e != nil {
			Log("Search failed: %v", e)
		}
		every := time.Hour
		if cloudOn() {
			every = 5 * time.Minute
		}
		if time.Since(last.Round(0)) >= every { // wall clock: also counts the time the Mac slept
			last = time.Now()
			if e := try(func() {
				if cloudOn() {
					cloudCycle()
				} else {
					syncAll()
				}
			}); e != nil {
				Log("Auto sync failed: %v", e)
			}
		}
		mu.Unlock()
	}
}
