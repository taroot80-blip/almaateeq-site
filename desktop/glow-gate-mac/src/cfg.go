package main

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
)

type Config struct {
	IP       string `json:"ip"`
	User     string `json:"user"`
	Door     int    `json:"door"`
	HTTPS    bool   `json:"https"`
	Probed   bool   `json:"probed"`
	CertFP   string `json:"certFP"`
	CloudURL string `json:"cloudUrl"`
	CloudKey string `json:"cloudKey"`
	HasPass  bool   `json:"hasPass"`
	HasToken bool   `json:"hasToken"`
	Auto     bool   `json:"auto"`
	Mode     string `json:"mode"`
	Serial   string `json:"serial"`
	Mac      string `json:"mac"`
	Model    string `json:"model"`
	AutoOpen bool   `json:"autoOpen"`
	EvFrom   string `json:"evFrom"`
	Refused  string `json:"refused"` // the terminal refused this saved password: never tried again by itself, even after a restart
	LockTill int64  `json:"lockTill"`
	MD5      bool   `json:"md5"`
	PinOwner string `json:"pinOwner"`
	PinStaff string `json:"pinStaff"`
}

var cfg = Config{IP: "192.168.1.64", User: "admin", Door: 1, Auto: true, Mode: "auto", AutoOpen: true}
var pass, token string

// The gym's website. Both values are public: every visitor's browser receives them. The secret is the gate token
const siteURL, siteKey = "https://vgjefkcizxhzmpvuodfw.supabase.co", "sb_publishable_5tW0i8vo4XIo2qZtg0Dbzg_7tfNhIlb"

func loadCfg() {
	if b, e := os.ReadFile(filepath.Join(dir, "gate-config.json")); e == nil {
		must(json.Unmarshal(b, &cfg))
	}
	if cfg.CloudURL == "" && cfg.CloudKey == "" && !cfg.HasToken {
		cfg.CloudURL, cfg.CloudKey = siteURL, siteKey
	}
	if cfg.HasPass {
		pass = getSecret("terminal")
	}
	if cfg.HasToken {
		token = getSecret("token")
	}
}
func saveCfg() { b, _ := json.MarshalIndent(cfg, "", " "); writeFile("gate-config.json", b) }

// The terminal's password and the gate token live in the macOS Keychain, never in the program's files.
// They go to the security tool through its input, so they never appear in the list of running commands.
func setSecret(name, v string) {
	b := base64.StdEncoding.EncodeToString([]byte(v))
	if runtime.GOOS != "darwin" {
		writeFile("test-secret-"+name, []byte(b))
		return
	}
	c := exec.Command("/usr/bin/security", "-i")
	c.Stdin = strings.NewReader(fmt.Sprintf("add-generic-password -U -a \"%s\" -s \"Glow Gate\" -w \"%s\"\n", name, b))
	out, e := c.CombinedOutput()
	if e != nil || getSecret(name) != v {
		fail("Keychain did not save it: %s", strings.TrimSpace(string(out)))
	}
}
func getSecret(name string) string {
	var b []byte
	var e error
	if runtime.GOOS != "darwin" {
		b, e = os.ReadFile(filepath.Join(dir, "test-secret-"+name))
	} else {
		b, e = exec.Command("/usr/bin/security", "find-generic-password", "-a", name, "-s", "Glow Gate", "-w").Output()
	}
	if e != nil {
		return ""
	}
	v, _ := base64.StdEncoding.DecodeString(strings.TrimSpace(string(b)))
	return string(v)
}
