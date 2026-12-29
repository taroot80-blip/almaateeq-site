/* يكمل ما لا يعرفه متصفح التطبيق وحده: مشاركة الصور، وحفظها، والطباعة. لا يغيّر شيئًا في الصفحة. */
(function () {
  if (window.__sila || !window.SilaApp) return;
  window.__sila = 1;
  var read = function (f) {
    return new Promise(function (ok, no) {
      var r = new FileReader();
      r.onload = function () { ok({ name: f.name || 'sila.jpg', type: f.type || 'application/octet-stream', data: String(r.result).split(',')[1] || '' }); };
      r.onerror = function () { no(r.error); };
      r.readAsDataURL(f);
    });
  };
  var set = function (k, v) { try { Object.defineProperty(navigator, k, { value: v, configurable: true }); } catch (e) { } };
  set('canShare', function () { return true; });
  set('share', function (d) {
    d = d || {};
    return Promise.all([].slice.call(d.files || []).map(read)).then(function (l) {
      SilaApp.share([d.title, d.text, d.url].filter(Boolean).join('\n'), JSON.stringify(l));
    });
  });
  window.print = function () { SilaApp.print(document.title); };
  document.addEventListener('click', function (e) {
    var a = e.target && e.target.closest && e.target.closest('a[download]');
    if (!a || !/^(blob|data):/.test(a.href)) return;
    e.preventDefault();
    var n = a.download || 'sila.jpg';
    fetch(a.href).then(function (r) { return r.blob(); }).then(function (b) { return read(new File([b], n, { type: b.type })); })
      .then(function (f) { SilaApp.save(f.name, f.type, f.data); });
  }, true);
})();
