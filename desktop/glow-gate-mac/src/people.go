package main

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
)

const AC = "/ISAPI/AccessControl/"

func loadList(f string) []M {
	b, e := os.ReadFile(filepath.Join(dir, f))
	if os.IsNotExist(e) {
		return nil
	}
	must(e)
	if len(bytes.TrimSpace(b)) == 0 {
		return nil
	}
	v, e := parse(b)
	must(e)
	var o []M
	for _, x := range arr(v) {
		if m := obj(x); str(m["id"]) != "" {
			o = append(o, m)
		}
	}
	return o
}
func saveList(f string, l []M) {
	if l == nil {
		l = []M{}
	}
	b, _ := json.MarshalIndent(l, "", " ")
	writeFile(f, b)
}
func members() []M  { return loadList("members.json") }
func team() []M     { return loadList("team.json") }
func everyone() []M { return append(members(), team()...) }
func find(l []M, id string) M {
	for _, m := range l {
		if str(m["id"]) == id {
			return m
		}
	}
	return nil
}
func day(v any) time.Time {
	s := str(v)
	if len(s) >= 19 {
		if t, e := time.ParseInLocation("2006-01-02T15:04:05", strings.Replace(s[:19], " ", "T", 1), riy); e == nil {
			return t
		}
	}
	if len(s) < 10 {
		fail("تاريخ غير صحيح: %s", s)
	}
	t, e := time.ParseInLocation("2006-01-02", s[:10], riy)
	must(e)
	return t
}
func midnight(t time.Time) time.Time { return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, riy) }
func endOf(v any) time.Time          { return midnight(day(v)).AddDate(0, 0, 1).Add(-time.Second) }
func T(t time.Time) string           { return t.In(riy).Format("2006-01-02T15:04:05") }

// A member may open the door only when active and today is inside [start, end]
func allowed(m M) (ok bool) {
	try(func() {
		n := now()
		ok = str(m["status"]) == "active" && !n.Before(day(m["start"])) && !n.After(endOf(m["end"]))
	})
	return
}
func pushMember(m M) {
	b := day(m["start"])
	e := midnight(now()).Add(-time.Second) // closed: validity ends before today
	if str(m["status"]) == "active" && cfg.AutoOpen {
		e = endOf(m["end"])
	}
	if e.Before(b) {
		b = midnight(e)
	}
	n := []rune(str(m["name"]))
	if len(n) > 30 {
		n = n[:30]
	}
	id := str(m["id"])
	body := M{"UserInfo": M{"employeeNo": id, "name": string(n), "userType": "normal",
		"Valid":     M{"enable": true, "beginTime": T(b), "endTime": T(e), "timeType": "local"},
		"doorRight": strconv.Itoa(cfg.Door), "RightPlan": []M{{"doorNo": cfg.Door, "planTemplateNo": "1"}}}}
	if x := try(func() { isapiJSON("PUT", AC+"UserInfo/SetUp?format=json", body) }); x != nil {
		stop(x)
		if x := try(func() { isapiJSON("POST", AC+"UserInfo/Record?format=json", body) }); x != nil {
			stop(x)
			isapiJSON("PUT", AC+"UserInfo/Modify?format=json", body)
		}
	}
	if c := str(m["card"]); c != "" {
		cb := M{"CardInfo": M{"employeeNo": id, "cardNo": c, "cardType": "normalCard"}}
		if try(func() { isapiJSON("POST", AC+"CardInfo/Record?format=json", cb) }) != nil {
			try(func() { isapiJSON("PUT", AC+"CardInfo/Modify?format=json", cb) })
		}
	}
}

// only an answer from the terminal itself is worth a second way of asking
func stop(e error) {
	if !strings.HasPrefix(e.Error(), "HTTP ") {
		panic(e)
	}
}
func removeFromDevice(id string) {
	isapiJSON("PUT", AC+"UserInfo/Delete?format=json", M{"UserInfoDelCond": M{"EmployeeNoList": []M{{"employeeNo": id}}}})
}
func uploadFace(id string, jpg []byte) {
	bd := "----GlowGate" + randHex(16)
	meta, _ := json.Marshal(M{"faceLibType": "blackFD", "FDID": "1", "FPID": id})
	var w bytes.Buffer
	fmt.Fprintf(&w, "--%s\r\nContent-Disposition: form-data; name=\"FaceDataRecord\";\r\nContent-Type: application/json\r\n\r\n%s\r\n", bd, meta)
	fmt.Fprintf(&w, "--%s\r\nContent-Disposition: form-data; name=\"img\"; filename=\"face.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n", bd)
	w.Write(jpg)
	fmt.Fprintf(&w, "\r\n--%s--\r\n", bd)
	ct := "multipart/form-data; boundary=" + bd
	if e := try(func() { isapi("PUT", "/ISAPI/Intelligent/FDLib/FDSetUp?format=json", w.Bytes(), ct) }); e != nil {
		stop(e)
		isapi("POST", "/ISAPI/Intelligent/FDLib/FaceDataRecord?format=json", w.Bytes(), ct)
	}
}
func removeCard(no string) {
	if no != "" {
		isapiJSON("PUT", AC+"CardInfo/Delete?format=json", M{"CardInfoDelCond": M{"CardNoList": []M{{"cardNo": no}}}})
	}
}

// Waiting for a finger or a card takes longer than a normal order
func withWait(f func()) {
	isapiWait = 35 * time.Second
	defer func() { isapiWait = 15 * time.Second }()
	f()
}
func readCard() (no string) {
	withWait(func() { no = str(obj(isapiJSON("GET", AC+"CaptureCardInfo?format=json", nil)["CardInfo"])["cardNo"]) })
	if no == "" {
		fail("No card was read")
	}
	return
}

var fpRe = regexp.MustCompile(`<fingerData>\s*([A-Za-z0-9+/=\s]+?)\s*</fingerData>`)

func addFinger(m M, n int) {
	pushMember(m)
	var x string
	withWait(func() {
		x = isapiXML("POST", AC+"CaptureFingerPrint", fmt.Sprintf(`<CaptureFingerPrintCond version="2.0" xmlns="http://www.isapi.org/ver20/XMLSchema"><fingerNo>%d</fingerNo></CaptureFingerPrintCond>`, n))
	})
	g := fpRe.FindStringSubmatch(x)
	if g == nil {
		fail("No finger was read")
	}
	r := isapiJSON("POST", AC+"FingerPrint/SetUp?format=json", M{"FingerPrintCfg": M{"employeeNo": str(m["id"]), "enableCardReader": []int{1}, "fingerPrintID": n, "fingerType": "normalFP", "fingerData": strings.Join(strings.Fields(g[1]), "")}})
	for _, s := range arr(obj(r["FingerPrintStatus"])["StatusList"]) {
		v, ok := obj(s)["cardReaderRecvStatus"]
		if !ok || v == nil {
			continue
		}
		switch c := num(v); c {
		case 1:
		case 5, 6:
			fail("This finger is already registered")
		case 3:
			fail("The finger was not clear")
		case 4:
			fail("The terminal memory for fingers is full")
		default:
			fail("The terminal refused the finger (code %d)", c)
		}
	}
}
func removeFinger(id string, n int) {
	isapiJSON("POST", AC+"FingerPrint/SetUp?format=json", M{"FingerPrintCfg": M{"employeeNo": id, "enableCardReader": []int{1}, "fingerPrintID": n, "deleteFingerPrint": true}})
}

// What the terminal holds for these members. A count the terminal does not report stays empty
func getAccess(ids []string) []M {
	out := []M{}
	for i := 0; i < len(ids); i += 30 {
		var p []M
		for _, id := range ids[i:min(i+30, len(ids))] {
			p = append(p, M{"employeeNo": id})
		}
		j := isapiJSON("POST", AC+"UserInfo/Search?format=json", M{"UserInfoSearchCond": M{"searchID": randHex(16), "searchResultPosition": 0, "maxResults": 30, "EmployeeNoList": p}})
		for _, u := range arr(obj(j["UserInfoSearch"])["UserInfo"]) {
			if x := obj(u); str(x["employeeNo"]) != "" {
				out = append(out, M{"id": str(x["employeeNo"]), "face": x["numOfFace"], "fp": x["numOfFP"], "card": x["numOfCard"]})
			}
		}
	}
	return out
}
func pushAccess(ids []string) {
	if cloudOn() && len(ids) > 0 {
		if a := getAccess(ids); len(a) > 0 {
			rpc("gate_access", M{"rows": a})
		}
	}
}
func syncAll() M {
	ok, bad := 0, []string{}
	for _, m := range everyone() {
		if e := try(func() { pushMember(m) }); e != nil {
			bad = append(bad, str(m["name"])+": "+e.Error())
		} else {
			ok++
		}
	}
	Log("Sync: %d ok, %d failed", ok, len(bad))
	return M{"ok": ok, "failed": bad}
}

// The terminal answers in pages, oldest first, so every page is read until it says there are no more
func getEvents(from time.Time) []M {
	sid, pos, all, end := randHex(16), 0, []M{}, now()
	for pos < 6000 {
		j := obj(isapiJSON("POST", AC+"AcsEvent?format=json", M{"AcsEventCond": M{"searchID": sid, "searchResultPosition": pos, "maxResults": 30, "major": 5, "minor": 0, "startTime": T(from) + "+03:00", "endTime": T(end) + "+03:00"}})["AcsEvent"])
		l := arr(j["InfoList"])
		for _, x := range l {
			all = append(all, obj(x))
		}
		pos += len(l)
		if len(l) == 0 || str(j["responseStatusStrg"]) != "MORE" {
			break
		}
	}
	names, res := map[string]string{}, []M{}
	for _, m := range everyone() {
		names[str(m["id"])] = str(m["name"])
	}
	for _, e := range all {
		id := str(e["employeeNoString"])
		n := e["name"]
		if id != "" && names[id] != "" {
			n = names[id]
		}
		res = append(res, M{"time": e["time"], "id": e["employeeNoString"], "name": n, "minor": e["minor"], "how": e["currentVerifyMode"]})
	}
	return res
}
func clockGap() (g int) {
	try(func() {
		s := tag(isapiXML("GET", "/ISAPI/System/time", ""), "localTime")
		if len(s) >= 19 {
			t, e := time.ParseInLocation("2006-01-02T15:04:05", s[:19], riy)
			must(e)
			g = int(math.Round(time.Until(t).Minutes()))
		}
	})
	return
}
func b64(s string) []byte {
	if i := strings.Index(s, ","); i >= 0 {
		s = s[i+1:]
	}
	b, e := base64.StdEncoding.DecodeString(s)
	must(e)
	return b
}
