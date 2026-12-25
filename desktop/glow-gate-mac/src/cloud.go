package main

import (
	"bytes"
	"crypto/pbkdf2"
	"crypto/sha1"
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"
)

type sess struct {
	role string
	till time.Time
}

var (
	sessions = map[string]*sess{}
	pinBad   int
	pinUntil time.Time
	accNext  time.Time
)

func cloudOn() bool { return cfg.CloudURL != "" && cfg.CloudKey != "" && token != "" }
func rpc(fn string, p M) any {
	b := M{"token": token}
	for k, v := range p {
		b[k] = v
	}
	j, _ := json.Marshal(b)
	q, e := http.NewRequest("POST", strings.TrimRight(cfg.CloudURL, "/")+"/rest/v1/rpc/"+fn, bytes.NewReader(j))
	must(e)
	q.Header.Set("Content-Type", "application/json")
	q.Header.Set("apikey", cfg.CloudKey)
	q.Header.Set("Authorization", "Bearer "+cfg.CloudKey)
	r, e := (&http.Client{Timeout: 20 * time.Second}).Do(q)
	if e != nil {
		fail("Cannot reach the website database: %v", e)
	}
	defer r.Body.Close()
	t, e := io.ReadAll(r.Body)
	must(e)
	if r.StatusCode >= 300 {
		fail("Website database: %s", t)
	}
	if len(bytes.TrimSpace(t)) == 0 {
		return nil
	}
	v, e := parse(t)
	must(e)
	return v
}
func pullTeam() {
	d := now().Format("2006-01-02")
	r := obj(rpc("gate_team", M{"d1": d, "d2": d}))
	t, ok := r["team"]
	if !ok {
		return
	}
	old, list := team(), []M{}
	for _, v := range arr(t) {
		if x := obj(v); str(x["id"]) != "" {
			st := "cancelled"
			if truth(x["active"]) {
				st = "active"
			}
			list = append(list, M{"id": str(x["id"]), "kind": x["kind"], "name": x["name"], "phone": x["phone"], "email": x["email"], "start": x["start"], "end": "2037-12-30", "status": st, "card": x["card"]})
		}
	}
	saveList("team.json", list)
	dropOld(old, list)
}

// a card changed or taken away in the admin panel stops opening the door; a deleted person leaves the terminal
func dropOld(old, list []M) {
	for _, o := range old {
		id, c := str(o["id"]), str(o["card"])
		n := find(list, id)
		if n != nil && c != "" && str(n["card"]) != c && try(func() { removeCard(c) }) == nil {
			Log("Card of %s removed", id)
		}
		if n == nil && try(func() { removeFromDevice(id) }) == nil {
			Log("Removed %s from terminal (deleted on website)", id)
		}
	}
}
func pullPins() {
	r := obj(rpc("gate_pins", M{}))
	if r == nil {
		return
	}
	o, s := str(r["owner"]), str(r["staff"])
	if o != cfg.PinOwner || s != cfg.PinStaff {
		cfg.PinOwner, cfg.PinStaff = o, s
		saveCfg()
		sessions = map[string]*sess{}
		Log("Secret numbers updated")
	}
}
func testPin(pin, h string) bool {
	p := strings.Split(h, "$")
	if len(p) != 3 {
		return false
	}
	n, _ := strconv.Atoi(p[0])
	salt, e1 := base64.StdEncoding.DecodeString(p[1])
	want, e2 := base64.StdEncoding.DecodeString(p[2])
	if e1 != nil || e2 != nil || n < 1 {
		return false
	}
	got, e := pbkdf2.Key(sha1.New, pin, salt, n, 32)
	return e == nil && subtle.ConstantTimeCompare(got, want) == 1
}

// Who is asking: owner, staff, or nobody. Before any number is chosen the program stays open, as it was
func whoIs(q *http.Request) string {
	if cfg.PinOwner == "" {
		return "owner"
	}
	k := q.Header.Get("X-Glow")
	s := sessions[k]
	if s == nil {
		return ""
	}
	if time.Now().After(s.till) {
		delete(sessions, k)
		return ""
	}
	s.till = time.Now().Add(20 * time.Minute)
	return s.role
}
func pullCloud() int {
	v := rpc("gate_members", M{})
	rows, ok := v.([]any)
	if !ok {
		fail("Website database: unexpected answer")
	}
	old, list := members(), []M{}
	for _, y := range rows {
		if r := obj(y); str(r["id"]) != "" {
			list = append(list, M{"id": str(r["id"]), "name": r["name"], "phone": r["phone"], "email": r["email"], "plan": r["plan"], "start": r["start_date"], "end": r["end_date"], "status": r["status"], "card": r["card"]})
		}
	}
	saveList("members.json", list)
	dropOld(old, list)
	if e := try(pullTeam); e != nil {
		Log("Staff list failed: %v", e)
	}
	if e := try(pullPins); e != nil {
		Log("Secret numbers failed: %v", e)
	}
	return len(list)
}

// From the last successful upload, so days with this computer switched off are not lost (the terminal keeps them)
func pushEntries() {
	n := now()
	from := midnight(n).AddDate(0, 0, -1)
	if t, e := time.ParseInLocation("2006-01-02T15:04:05", cfg.EvFrom, riy); e == nil {
		from = t.Add(-time.Hour)
	}
	if from.After(n) {
		from = n.AddDate(0, 0, -1)
	}
	if from.Before(n.AddDate(0, 0, -31)) {
		from = n.AddDate(0, 0, -31)
	}
	ev := []M{}
	for _, e := range getEvents(from) {
		how, ok := str(e["how"]), true
		switch num(e["minor"]) {
		case 1:
			how = "card"
		case 38:
			how = "fingerprint"
		case 75:
			how = "face"
		default:
			ok = false
		}
		ev = append(ev, M{"id": e["id"], "name": e["name"], "time": e["time"], "how": how, "allowed": ok})
	}
	for i := 0; i < len(ev); i += 200 {
		rpc("gate_entries", M{"rows": ev[i:min(i+200, len(ev))]})
	}
	cfg.EvFrom = T(n)
	saveCfg()
}
func cloudCycle() M {
	n := pullCloud()
	r := syncAll()
	if e := try(pushEntries); e != nil {
		Log("Entries upload failed: %v", e)
	}
	if time.Now().After(accNext) {
		accNext = time.Now().Add(30 * time.Minute)
		var ids []string
		for _, m := range everyone() {
			ids = append(ids, str(m["id"]))
		}
		if e := try(func() { pushAccess(ids) }); e != nil {
			Log("Entry methods upload failed: %v", e)
		}
	}
	Log("Website sync: %d members", n)
	return r
}
