#!/bin/sh
# يجمع ملف التحديث GlowGate.zip و version.json والمثبّت GlowGate-Setup.exe من apps/glow/gate
# الاستعمال: build.sh "ما الجديد" "What is new"      (يحتاج nsis و zip)
set -e
D=$(cd "$(dirname "$0")/../.." && pwd); S=$D/apps/glow/gate
V=$(sed -n "s/^\$Version = '\(.*\)'.*/\1/p" "$S/GlowGate.ps1" | tr -d '\r')
[ -n "$V" ] || { echo "no version"; exit 1; }
# دوام الفريق: الملف نفسه الذي تستعمله لوحة الإدارة يُضمَّن في صفحة البرنامج
python3 - "$S/ui.html" "$D/apps/glow/team.js" <<'P'
import sys
p,j=sys.argv[1:3];s=open(p,encoding="utf-8",newline="").read();a,b="/*team:start*/","/*team:end*/"
i=s.index(a)+len(a);k=s.index(b);open(p,"w",encoding="utf-8",newline="").write(s[:i]+open(j,encoding="utf-8").read().replace("</","<\\/")+s[k:])
P
rm -f "$S/GlowGate.zip"
(cd "$S" && zip -Xq GlowGate.zip GlowGate.ps1 ui.html Start-GlowGate.bat README-AR.txt glow.ico)
python3 - "$S" "$V" "$1" "$2" <<'P'
import sys,json,hashlib
s,v,n,e=sys.argv[1:5]
json.dump({"version":v,"sha256":hashlib.sha256(open(s+"/GlowGate.zip","rb").read()).hexdigest(),"notes":n,"notesEn":e},open(s+"/version.json","w",encoding="utf-8"),ensure_ascii=False,indent=1)
P
makensis -V2 -INPUTCHARSET UTF8 -DVER="$V" -DSRC="$S" -DOUT="$S/GlowGate-Setup.exe" "$D/desktop/glow-gate/setup.nsi"
echo "$V"; cat "$S/version.json"; ls -l "$S"
