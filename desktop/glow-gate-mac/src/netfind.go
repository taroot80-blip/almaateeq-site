package main

import (
	"net"
	"net/http"
	"os/exec"
	"regexp"
	"strings"
	"sync"
	"time"
)

type adapter struct {
	kind string
	n    *net.IPNet
	ifc  net.Interface
}

var (
	found    []M
	findNext time.Time
	findWait = 60 * time.Second
)

// Wi-Fi and Ethernet ports as macOS names them; bridges, VPNs and virtual ports are left out
func ports() map[string]string {
	b, e := exec.Command("/usr/sbin/networksetup", "-listallhardwareports").Output()
	if e != nil {
		return nil
	}
	o, name := map[string]string{}, ""
	for _, l := range strings.Split(string(b), "\n") {
		if x, ok := strings.CutPrefix(l, "Hardware Port: "); ok {
			name = x
		} else if d, ok := strings.CutPrefix(l, "Device: "); ok && !strings.Contains(name, "Bridge") && !strings.Contains(name, "Bluetooth") {
			o[strings.TrimSpace(d)] = "lan"
			if strings.Contains(name, "Wi-Fi") || strings.Contains(name, "AirPort") {
				o[strings.TrimSpace(d)] = "wifi"
			}
		}
	}
	return o
}
func adapters() []adapter {
	var out []adapter
	p := ports()
	l, _ := net.Interfaces()
	for _, i := range l {
		if i.Flags&net.FlagUp == 0 || i.Flags&net.FlagLoopback != 0 || i.Flags&net.FlagPointToPoint != 0 {
			continue
		}
		k := p[i.Name]
		if k == "" && strings.HasPrefix(i.Name, "e") {
			k = "lan"
		}
		if k == "" {
			continue
		}
		as, _ := i.Addrs()
		for _, a := range as {
			if n, ok := a.(*net.IPNet); ok && n.IP.To4() != nil && !n.IP.IsLinkLocalUnicast() {
				out = append(out, adapter{k, &net.IPNet{IP: n.IP.To4(), Mask: n.Mask}, i})
			}
		}
	}
	return out
}
func host(s string) string {
	if h, _, e := net.SplitHostPort(s); e == nil {
		return h
	}
	return s
}
func viaOf(ip string, ads []adapter) string {
	a, k := net.ParseIP(host(ip)), ""
	for _, d := range ads {
		if a != nil && d.n.Contains(a) {
			if k != "" && k != d.kind {
				return "both"
			}
			k = d.kind
		}
	}
	return k
}

var macRe = regexp.MustCompile(`(?i)\b([0-9a-f]{1,2}(?::[0-9a-f]{1,2}){5})\b`)

func cleanMac(s string) string {
	return strings.ToUpper(regexp.MustCompile(`[^0-9A-Fa-f]`).ReplaceAllString(s, ""))
}

// macOS drops the leading zero of each part (8:0:2b…), so every part is made two digits again
func arpMac(ip string) string {
	b, _ := exec.Command("/usr/sbin/arp", "-n", ip).Output()
	m := macRe.FindString(string(b))
	if m == "" {
		return ""
	}
	o := ""
	for _, p := range strings.Split(m, ":") {
		if len(p) == 1 {
			p = "0" + p
		}
		o += p
	}
	return strings.ToUpper(o)
}

// Asks every address of the network whether it speaks the terminal's language. No password is sent
func findByScan(ads []adapter) []M {
	seen, ips := map[string]bool{}, []string{}
	for _, d := range ads {
		b := d.n.IP.To4()
		for i := 1; i < 255; i++ { // the /24 around this Mac, like the Windows program
			s := net.IPv4(b[0], b[1], b[2], byte(i)).String()
			if !seen[s] && s != d.n.IP.String() {
				seen[s] = true
				ips = append(ips, s)
			}
		}
	}
	var out []M
	var wg sync.WaitGroup
	var lk sync.Mutex
	sem := make(chan bool, 100)
	for _, h := range ips {
		wg.Add(1)
		go func() {
			defer wg.Done()
			sem <- true
			defer func() { <-sem }()
			for _, pt := range []string{"80", "443"} {
				c, e := net.DialTimeout("tcp", net.JoinHostPort(h, pt), 900*time.Millisecond)
				if e != nil {
					continue
				}
				c.Close()
				if speaks(h, pt == "443") {
					lk.Lock()
					out = append(out, M{"ip": h, "mac": arpMac(h), "model": "", "serial": ""})
					lk.Unlock()
					return
				}
			}
		}()
	}
	wg.Wait()
	for _, x := range out {
		if cfg.Mac != "" && x["mac"] == cfg.Mac {
			x["model"], x["serial"] = cfg.Model, cfg.Serial
			return []M{x}
		}
	}
	return out
}
func speaks(h string, tls bool) bool {
	s := "http://"
	if tls {
		s = "https://"
	}
	r, e := scanClient.Get(s + h + "/ISAPI/System/deviceInfo")
	if e != nil {
		return false
	}
	r.Body.Close()
	return r.StatusCode == http.StatusUnauthorized && strings.Contains(strings.Join(r.Header.Values("WWW-Authenticate"), " "), "Digest")
}

// The maker's own search call (SADP): the terminal answers with its model, serial and address
func findBySadp(ads []adapter) []M {
	var out []M
	var lk sync.Mutex
	var wg sync.WaitGroup
	g := &net.UDPAddr{IP: net.IPv4(239, 255, 255, 250), Port: 37020}
	u := strings.ToUpper(randHex(16))
	u = u[:8] + "-" + u[8:12] + "-" + u[12:16] + "-" + u[16:20] + "-" + u[20:]
	msg := []byte(`<?xml version="1.0" encoding="utf-8"?><Probe><Uuid>` + u + `</Uuid><Types>inquiry</Types></Probe>`)
	done := map[string]bool{}
	for _, d := range ads {
		if done[d.ifc.Name] {
			continue
		}
		done[d.ifc.Name] = true
		ifc := d.ifc
		c, e := net.ListenMulticastUDP("udp4", &ifc, g)
		if e != nil {
			Log("Search call failed on %s: %v", ifc.Name, e)
			continue
		}
		wg.Add(1)
		go func() {
			defer wg.Done()
			defer c.Close()
			c.WriteToUDP(msg, g)
			c.SetReadDeadline(time.Now().Add(2500 * time.Millisecond))
			b := make([]byte, 8192)
			for {
				n, _, e := c.ReadFromUDP(b)
				if e != nil {
					return
				}
				t := string(b[:n])
				ip := tag(t, "IPv4Address")
				if !strings.Contains(t, "<ProbeMatch>") || net.ParseIP(ip) == nil {
					continue
				}
				lk.Lock()
				dup := false
				for _, x := range out {
					dup = dup || x["ip"] == ip
				}
				if !dup {
					out = append(out, M{"ip": ip, "mac": cleanMac(tag(t, "MAC")), "model": tag(t, "DeviceDescription"), "serial": tag(t, "DeviceSN")})
				}
				lk.Unlock()
			}
		}()
	}
	wg.Wait()
	return out
}
func isMine(x M) bool {
	return cfg.Mac != "" && x["mac"] == cfg.Mac || cfg.Serial != "" && x["serial"] == cfg.Serial
}

// The remembered terminal; or, before the first connection, the only door terminal that answered the maker's call
func pickOne(l []M) M {
	var best M
	if cfg.Mac != "" || cfg.Serial != "" {
		for _, x := range l {
			if isMine(x) && (best == nil || best["via"] == "wifi") {
				best = x
			}
		}
		return best
	}
	for _, x := range l {
		if strings.HasPrefix(str(x["model"]), "DS-K") {
			if best != nil && best["serial"] != x["serial"] {
				return nil
			}
			best = x
		}
	}
	return best
}
func findTerminals(full bool) []M {
	var want []adapter
	for _, a := range adapters() {
		if cfg.Mode == "auto" || a.kind == cfg.Mode {
			want = append(want, a)
		}
	}
	l := []M{}
	if full {
		l = append(l, findBySadp(want)...)
	}
	if !full || pickOne(l) == nil {
		for _, x := range findByScan(want) {
			dup := false
			for _, y := range l {
				dup = dup || y["ip"] == x["ip"]
			}
			if !dup {
				l = append(l, x)
			}
		}
	}
	for _, x := range l {
		x["via"], x["mine"] = viaOf(str(x["ip"]), want), isMine(x)
	}
	return l
}
func useTerminal(x M) {
	if ip := str(x["ip"]); cfg.IP != ip {
		Log("Terminal found at %s (was %s)", ip, cfg.IP)
		cfg.IP = ip
		cfg.Probed = false
		saveCfg()
	}
	offUntil, needFind, findWait = time.Time{}, false, 60*time.Second
}
func autoConnect(full bool) bool {
	found = findTerminals(full)
	if t := pickOne(found); t != nil && t["via"] != "" {
		useTerminal(t)
		return true
	}
	return false
}
func autoTick() {
	if !cfg.Auto || !needFind || (cfg.Mac == "" && cfg.Serial == "") || time.Now().Before(findNext) {
		return
	}
	needFind = false
	defer func() { findNext = time.Now().Add(findWait); findWait = min(300*time.Second, findWait*2) }()
	autoConnect(false)
}
func netInfo() M {
	a, has := adapters(), []string{}
	for _, x := range a {
		if len(has) == 0 || (has[0] != x.kind && len(has) == 1) {
			has = append(has, x.kind)
		}
	}
	return M{"auto": cfg.Auto, "mode": cfg.Mode, "ip": cfg.IP, "via": viaOf(cfg.IP, a), "known": cfg.Mac != "" || cfg.Serial != "", "has": has, "open": cfg.AutoOpen}
}
