# Glow Gate للماك (1.8.3)

برنامج بوابة Glow Fitness نفسه، مكتوب بلغة Go ليعمل على الماك (Intel وApple Silicon، من macOS 13).
يستعمل واجهة ويندوز `apps/glow/gate/ui.html`، ويعدّلها `src/patch_ui.py` وقت البناء.

- **ملف التنصيب الجاهز:** `dist/GlowGate-Mac.pkg`
- **الإعدادات على الماك:** `~/Library/Application Support/GlowGate`
- **الأسرار:** كلمة سر جهاز البصمة ورمز البوابة في Keychain، ولا تُحفظ في هذا المستودع.
- **الاتصال بالجهاز:** يختار `http` أو `https` وحده. تُحفظ شهادة الجهاز عند أول اتصال، ويُرفض غيرها حتى تُحفظ الإعدادات من جديد.
- **رقم النسخة:** غيّره في `src/main.go` و`build.sh` معًا.

## البناء (على لينكس)

الأدوات في مجلد `tools` أو في المسار `TOOLS`:

- `bomutils`: من github.com/hogliux/bomutils
- `xar/xar`: من github.com/mackyle/xar
- `rc`: بالأمر `cargo install apple-codesign --locked --root tools/rc`

ومعها Go 1.27 وPython مع Pillow وcpio وzip، ثم:

    TOOLS=/path/to/tools bash build.sh

## الاختبار

    (cd src && python3 patch_ui.py && go build -o /tmp/gg .) && sudo python3 test.py

يحاكي جهاز البصمة والموقع، ولا يتصل بأي منهما فعلًا.

الملف غير موقّع لدى Apple، فيُفتح أول مرة من Privacy & Security ثم Open Anyway.
