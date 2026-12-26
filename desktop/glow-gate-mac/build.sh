#!/bin/bash
# يبني ملف تنصيب الماك في dist (الأدوات اللازمة في README-AR.md)
set -e
cd "$(dirname "$0")"; T=${TOOLS:-$PWD/tools}; (cd src && python3 patch_ui.py); V=1.8.2; rm -rf root pkg dist; A="root/Applications/Glow Gate.app/Contents"; mkdir -p "$A/MacOS" "$A/Resources" pkg/GlowGate.pkg scripts dist
for a in amd64 arm64; do (cd src; GOOS=darwin GOARCH=$a CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -B gobuildid" -o ../gg-$a .); done
python3 - "$A" <<'P'
import struct,sys,plistlib
from PIL import Image
A=sys.argv[1]
S=[(0x01000007,3,open('gg-amd64','rb').read(),12),(0x0100000c,0,open('gg-arm64','rb').read(),14)]
o=1<<14;h=struct.pack('>II',0xcafebabe,2);body=b''
for t,s,d,al in S:
    o=(o+(1<<14)-1)&~((1<<14)-1);h+=struct.pack('>5I',t,s,o,len(d),14);S[S.index((t,s,d,al))]=(o,d);o+=len(d)
f=bytearray(o);f[:len(h)]=h
for x,d in S:f[x:x+len(d)]=d
open(A+'/MacOS/GlowGate','wb').write(f)
im=Image.open('icon.png').convert('RGBA');c=Image.new('RGBA',(1024,1024));k=im.resize((824,824),3)
from PIL import ImageDraw
m=Image.new('L',(824,824));ImageDraw.Draw(m).rounded_rectangle((0,0,823,823),185,fill=255);c.paste(k,(100,100),m);c.save(A+'/Resources/AppIcon.icns')
plistlib.dump(dict(CFBundleName='Glow Gate',CFBundleDisplayName='Glow Gate',CFBundleIdentifier='com.almaateeq.glowgate',CFBundleExecutable='GlowGate',CFBundleIconFile='AppIcon',CFBundlePackageType='APPL',CFBundleInfoDictionaryVersion='6.0',CFBundleShortVersionString='1.8.2',CFBundleVersion='1.8.2',LSMinimumSystemVersion='13.0',LSUIElement=True,NSHighResolutionCapable=True,NSHumanReadableCopyright='© 2026 Mohammad Ali Almaateeq',NSLocalNetworkUsageDescription='يتصل Glow Gate بجهاز البصمة والوجه على شبكة النادي ليفتح الباب للمشتركات.'),open(A+'/Info.plist','wb'))
P
chmod 755 "$A/MacOS/GlowGate"
$T/rc/bin/rcodesign sign "root/Applications/Glow Gate.app" 2>&1 | tail -1
cat > scripts/preinstall <<'S'
#!/bin/sh
/usr/bin/pkill -f "Glow Gate.app/Contents/MacOS/GlowGate" || true
exit 0
S
cat > scripts/postinstall <<'S'
#!/bin/sh
U=$(/usr/bin/stat -f %Su /dev/console)
if [ -n "$U" ] && [ "$U" != root ] && [ "$U" != loginwindow ]; then
  /bin/launchctl asuser "$(/usr/bin/id -u "$U")" /usr/bin/sudo -u "$U" /usr/bin/open "/Applications/Glow Gate.app" || true
fi
exit 0
S
chmod 755 scripts/*
P=pkg/GlowGate.pkg; chmod 775 root/Applications
(cd root && find . | cpio -o --format odc --owner 0:80 2>/dev/null | gzip -c) > $P/Payload
(cd scripts && find . | cpio -o --format odc --owner 0:0 2>/dev/null | gzip -c) > $P/Scripts
$T/bomutils/build/bin/mkbom -u 0 -g 80 root $P/Bom
N=$(find root | wc -l); K=$(du -sk root | cut -f1)
cat > $P/PackageInfo <<X
<?xml version="1.0" encoding="utf-8"?>
<pkg-info overwrite-permissions="false" relocatable="false" identifier="com.almaateeq.glowgate.pkg" postinstall-action="none" version="$V" format-version="2" auth="root">
  <payload numberOfFiles="$N" installKBytes="$K"/>
  <scripts><preinstall file="./preinstall"/><postinstall file="./postinstall"/></scripts>
  <bundle path="./Applications/Glow Gate.app" id="com.almaateeq.glowgate" CFBundleShortVersionString="1.8.2" CFBundleVersion="1.8.2"/>
</pkg-info>
X
cat > pkg/Distribution <<X
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="1">
  <title>Glow Gate</title>
  <options customize="never" require-scripts="false" rootVolumeOnly="true" hostArchitectures="x86_64,arm64"/>
  <volume-check><allowed-os-versions><os-version min="13.0"/></allowed-os-versions></volume-check>
  <choices-outline><line choice="default"><line choice="gate"/></line></choices-outline>
  <choice id="default"/>
  <choice id="gate" visible="false" title="Glow Gate"><pkg-ref id="com.almaateeq.glowgate.pkg"/></choice>
  <pkg-ref id="com.almaateeq.glowgate.pkg" version="$V" installKBytes="$K" onConclusion="none">#GlowGate.pkg</pkg-ref>
</installer-gui-script>
X
(cd pkg && $T/xar/xar/src/xar --compression none -cf ../dist/GlowGate-Mac.pkg Distribution GlowGate.pkg)
(cd root/Applications && zip -qry ../../dist/GlowGate-Mac.zip "Glow Gate.app")
