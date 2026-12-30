/* يكمّل ما لا تملكه نافذة الويب داخل التطبيق: الحفظ والمشاركة والطباعة والنسخ ولون شريط الهاتف.
   يعمل قبل كل صفحة من glowfitness.app، ولا يقرأ كلمة سر ولا يرسل شيئًا خارج الهاتف. */
(function () {
  if (window.top !== window || window.__glowShim || !window.GlowShell) return;
  window.__glowShim = 1;
  var A = window.GlowShell, post = function (o) { A.postMessage(JSON.stringify(o)); };
  var PART = 384 * 1024;

  function b64(blob) {
    return new Promise(function (ok, no) {
      var r = new FileReader();
      r.onload = function () { ok(String(r.result).split(",")[1] || ""); };
      r.onerror = function () { no(r.error); };
      r.readAsDataURL(blob);
    });
  }
  /* الملف يصل إلى التطبيق أجزاءً، فلا تمتلئ الذاكرة بنسخة احتياطية كبيرة */
  async function send(blob, name, end) {
    var id = Date.now().toString(36) + Math.random().toString(36).slice(2, 10);
    post({ t: "start", id: id, name: name || "glow-fitness", mime: blob.type || "" });
    try {
      for (var i = 0; i < blob.size; i += PART) post({ t: "part", id: id, d: await b64(blob.slice(i, i + PART)) });
    } catch (e) { post({ t: "drop", id: id }); throw e; }
    end.id = id; post(end);
  }

  /* التنزيل: كل رابط يحمل download */
  function save(a) {
    var u; try { u = new URL(a.href, location.href); } catch (e) { return false; }
    if (!/^(blob|data):$/.test(u.protocol) && u.origin !== location.origin) return false;
    var name = a.getAttribute("download") || decodeURIComponent(u.pathname.split("/").pop() || "") || "glow-fitness";
    if (/^blob:/.test(u.href) && !a.getAttribute("download")) name = "glow-fitness";
    fetch(u.href).then(function (r) { if (!r.ok) throw 0; return r.blob(); })
      .then(function (b) { return send(b, name, { t: "save" }); })
      .catch(function () { post({ t: "fail" }); });
    return true;
  }
  var click = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    if (this.hasAttribute("download") && this.href && !this.isConnected && save(this)) return;
    return click.call(this);
  };
  document.addEventListener("click", function (e) {
    var a = e.target && e.target.closest && e.target.closest("a[download][href]");
    if (a && !e.defaultPrevented && save(a)) e.preventDefault();
  });

  /* المشاركة: نافذة أندرويد نفسها، بصورة أو نص أو كليهما */
  var share = async function (d) {
    d = d || {};
    var f = d.files && d.files[0], text = [d.text, d.url].filter(Boolean).join("\n");
    if (!f && !text) throw new TypeError("nothing to share");
    if (f) await send(f, f.name, { t: "share", text: text }); else post({ t: "share", text: text });
  };
  try {
    Object.defineProperty(Navigator.prototype, "share", { value: share, configurable: true, writable: true });
    Object.defineProperty(Navigator.prototype, "canShare", { value: function (d) { return !!d && (!d.files || d.files.length === 1); }, configurable: true, writable: true });
  } catch (e) { }
  try { if (window.Clipboard) Clipboard.prototype.writeText = function (t) { post({ t: "copy", d: String(t) }); return Promise.resolve(); }; } catch (e) { }

  /* الطباعة: تعدّ الصفحة نفسها للطباعة ثم تعيدها عند afterprint، فلا يصلها الخبر إلا بعد انتهاء نافذة الطباعة كلها */
  var printing = false;
  addEventListener("afterprint", function (e) { if (printing && e.isTrusted) e.stopImmediatePropagation(); }, true);
  addEventListener("beforeprint", function (e) { if (printing && e.isTrusted) e.stopImmediatePropagation(); }, true);
  window.print = function () {
    if (printing) return;
    dispatchEvent(new Event("beforeprint")); printing = true;
    post({ t: "print", name: document.title || "Glow Fitness" });
  };
  window.__glowPrinted = function () { if (!printing) return; printing = false; dispatchEvent(new Event("afterprint")); };

  /* لون شريطي الهاتف ولغة رسائل التطبيق يتبعان الصفحة */
  var last = "";
  function look() {
    var d = document.documentElement, m = document.querySelector('meta[name="theme-color"]'), s = d.dataset.skin;
    var c = s === "bardi" ? "#EADBA8" : s === "bunni" ? "#2B1A10" : m && /^#[0-9a-f]{6}$/i.test(m.content) ? m.content : "#1A120B";
    var k = c + (d.lang === "en" ? "en" : "ar");
    if (k !== last) { last = k; post({ t: "look", c: c, en: d.lang === "en" }); }
  }
  function watch() {
    look();
    new MutationObserver(look).observe(document.documentElement, { attributes: true, attributeFilter: ["data-skin", "data-mode", "lang"] });
    var m = document.querySelector('meta[name="theme-color"]');
    if (m) new MutationObserver(look).observe(m, { attributes: true });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", watch); else watch();

  /* لون اللوحة يتبع وضع الهاتف الليلي والنهاري. وزر اللوحة نفسه (الشمس والقمر) اختيار يدوي يثبّت اللون،
     وزر «تلقائي» الذي يضيفه التطبيق بجانبه يعيده إلى اتباع الهاتف. كل ذلك على هذا الجهاز وحده */
  if (/\/admin(\.html)?$/.test(location.pathname)) (function () {
    var KEY = "glow-app-auto", LOOK = "gf-admin-look", night = !!window.__glowNight0, btn = null;
    var get = function (k) { try { return localStorage.getItem(k); } catch (e) { return null; } };
    var set = function (k, v) { try { localStorage.setItem(k, v); } catch (e) { } };
    var auto = function () { return get(KEY) !== "0"; };
    var want = function () { return night ? "bunni" : "bardi"; };
    if (auto()) set(LOOK, want());                 /* قبل أن ترسم الصفحة شيئًا، فلا وميض */
    var follow = function () {
      if (!auto()) return;
      set(LOOK, want());
      if (document.documentElement.dataset.skin === want()) return;
      try { skin(want()); } catch (e) { document.documentElement.dataset.skin = want(); }
    };
    var paint = function () {
      post({ t: "auto", on: auto() });
      if (!btn) return;
      btn.className = auto() ? "btn sm" : "btn ghost sm";
      btn.setAttribute("aria-pressed", String(auto()));
    };
    window.__glowNight = function (n) { night = !!n; follow(); };
    document.addEventListener("click", function (e) {
      if (e.target.closest && e.target.closest("#skB")) { set(KEY, "0"); paint(); }
    }, true);
    document.addEventListener("DOMContentLoaded", function () {
      var s = document.getElementById("skB"), en = document.documentElement.lang === "en";
      if (s) {
        btn = document.createElement("button");
        btn.type = "button"; btn.id = "glowAuto"; btn.dataset.ntr = "";
        btn.textContent = en ? "Auto" : "تلقائي";
        btn.title = en ? "Colours follow the phone's light and dark mode" : "الألوان تتبع وضع الهاتف النهاري والليلي";
        btn.onclick = function () {
          set(KEY, "1"); follow(); paint();
          if (window.toast) window.toast(en ? "Colours now follow your phone" : "الألوان تتبع هاتفك الآن");
        };
        s.after(btn);
      }
      paint();
    });
  })();

  /* زر الرجوع يغلق المفتوح أولًا، بالزر الذي تضعه الصفحة نفسها حتى تنبّه إلى ما لم يُحفظ */
  window.__glowBack = function () {
    var q = function (s) { var l = document.querySelectorAll(s); return l[l.length - 1]; };
    var w = q("body > .modal");
    if (w) { var b = w.querySelector("[data-no]") || w.querySelector("[data-x]"); if (b) { b.click(); return 1; } }
    var p = document.querySelector("#preD.on [data-x]"); if (p) { p.click(); return 1; }
    var g = document.querySelector(".sheet.on") && document.getElementById("scrim"); if (g) { g.click(); return 1; }
    return 0;
  };
})();
