#!/bin/bash
# ينشئ مفتاح الرفع لتطبيق «مفتاح الإعلانات» على هذا الجهاز، وينسخ نصه، ويفتح صفحة السر في GitHub.
# لا يرسل شيئًا إلى أي مكان؛ كلمة السر تكتبها أنت ولا تظهر على الشاشة.
set -e
cd "$HOME/Desktop"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
echo ""
echo "== 1) إنشاء المفتاح =="
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$T/k.pem" -out "$T/c.pem" -days 10000 \
  -subj "/CN=Almaateeq Apps/O=almaateeq.com/C=KW" 2>/dev/null
while true; do
  printf "اكتب كلمة سر للمفتاح (لن تظهر وأنت تكتبها) ثم Enter: "
  IFS= read -r -s PW1 </dev/tty; echo ""
  printf "اكتبها مرة ثانية ثم Enter: "
  IFS= read -r -s PW2 </dev/tty; echo ""
  if [ "$PW1" != "$PW2" ]; then echo "الكلمتان مختلفتان، أعد المحاولة."; continue; fi
  if [ ${#PW1} -lt 6 ]; then echo "اجعلها 6 أحرف أو أكثر."; continue; fi
  break
done
export MIFTAH_PW="$PW1"; unset PW1 PW2
rm -f miftah-upload.p12
openssl pkcs12 -export -inkey "$T/k.pem" -in "$T/c.pem" -name upload -out miftah-upload.p12 -passout env:MIFTAH_PW
unset MIFTAH_PW
N=$(base64 -i miftah-upload.p12 | tr -d '\n' | wc -c | tr -d ' ')
if [ "$N" -lt 2000 ]; then echo "تعذّر إنشاء المفتاح (الطول $N). صوّر هذه النافذة وأرسلها."; exit 1; fi
K="$(base64 -i miftah-upload.p12 | tr -d '\n')"
# يبقى نص المفتاح في الحافظة طوال هذه الخطوة، حتى لو نُسخ شيء آخر
( while :; do printf "%s" "$K" | pbcopy; sleep 1; done ) &
LOOP=$!
trap 'kill $LOOP 2>/dev/null; rm -rf "$T"' EXIT
echo ""
echo "== 2) تم: المفتاح على سطح المكتب (miftah-upload.p12)، ونصه في الحافظة ($N حرفًا) =="
echo "احفظ الملف وكلمة السر في مجلد «كلمات السر» في Drive."
echo ""
echo "ستنفتح الآن صفحة MIFTAH_UPLOAD_KEYSTORE:"
echo "   امسح ما في المربع، ثم الصق بـ ⌘V، ثم اضغط Update secret."
open "https://github.com/taroot80-blip/almaateeq-site/settings/secrets/actions/MIFTAH_UPLOAD_KEYSTORE"
echo ""
read -r -p "بعد Update secret عُد هنا واضغط Enter... " _ </dev/tty
kill $LOOP 2>/dev/null
printf "" | pbcopy
open "https://github.com/taroot80-blip/almaateeq-site/settings/secrets/actions/MIFTAH_UPLOAD_PASSWORD"
echo ""
echo "== 3) في صفحة MIFTAH_UPLOAD_PASSWORD امسح ما في المربع واكتب كلمة السر نفسها بيدك، ثم Update secret. انتهيت. =="
