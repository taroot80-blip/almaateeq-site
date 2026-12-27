/* «مفتاح الإعلانات»: ما يُسمح به وما يُحظر من الإعلانات. ملف واحد للوحتين /ads/ و/miftah/.
   التقييم (G…MA) يصل إلى التطبيق من المفتاح مباشرة إن كان فيه ملف الربط الجديد.
   الفئات لا تتيح جوجل تغييرها إلا من صفحة AdMob، فتُختار هنا، ثم تُعرض خطوات ما بقي منها. */
(() => {
const S = [ // [الرمز، العربية، الاسم في AdMob، توضيح]
  ['sex', 'الإشارة إلى الجنس', 'Reference to sex'],
  ['sexual_health', 'الصحة الجنسية والإنجابية', 'Sexual and reproductive health'],
  ['birth_control', 'منع الحمل', 'Birth control'],
  ['dating', 'المواعدة والتعارف', 'Dating'],
  ['cosmetic', 'التجميل وتعديل الجسم', 'Cosmetic procedures & body modification'],
  ['weight_loss', 'إنقاص الوزن', 'Weight loss'],
  ['sensational', 'الإثارة والعناوين الصادمة', 'Sensationalism'],
  ['religion', 'الدين', 'Religion'],
  ['politics', 'السياسة', 'Politics'],
  ['drugs', 'الأدوية والمكملات', 'Drugs & supplements'],
  ['get_rich', 'الثراء السريع', 'Get rich quick'],
  ['social_casino', 'ألعاب الكازينو بلا مال', 'Social Casino Games'],
];
const R = [['gambling', 'القمار والمراهنات', 'Gambling & Betting (18+)'], ['alcohol', 'الكحول', 'Alcohol']];
const G = [
  ['g_swimwear', 'ملابس السباحة', 'Apparel › Swimwear'], ['g_underwear', 'الملابس الداخلية', 'Apparel › Underwear'],
  ['g_apparel', 'الملابس كلها', 'Apparel'], ['g_beauty', 'الجمال والعناية', 'Beauty & Personal Care'],
  ['g_arts', 'الفنون والترفيه', 'Arts & Entertainment'], ['g_nightlife', 'المطاعم والسهر', 'Dining & Nightlife'],
  ['g_finance', 'المال والتمويل', 'Finance'], ['g_health', 'الصحة', 'Health'],
  ['g_estate', 'العقارات', 'Real Estate'], ['g_vehicles', 'السيارات', 'Vehicles'],
  ['g_food', 'الطعام والبقالة', 'Food & Groceries'], ['g_family', 'الأسرة والمجتمع', 'Family & Community'],
  ['g_home', 'المنزل والحديقة', 'Home & Garden'], ['g_law', 'القانون والحكومة', 'Law & Government'],
  ['g_gifts', 'المناسبات والهدايا', 'Occasions & Gifts'], ['g_internet', 'الإنترنت والاتصالات', 'Internet & Telecom'],
  ['g_tech', 'الحاسوب والإلكترونيات', 'Computers & Consumer Electronics'], ['g_edu', 'الوظائف والتعليم', 'Jobs & Education'],
  ['g_books', 'الأخبار والكتب', 'News, Books & Publications'], ['g_sports', 'الرياضة واللياقة', 'Sports & Fitness'],
  ['g_travel', 'السفر والسياحة', 'Travel & Tourism'], ['g_hobby', 'الهوايات', 'Hobbies & Leisure'],
];
const RATE = [['G', 'للجميع', 'Everyone'], ['PG', 'بإشراف الأهل', 'Parental guidance'], ['T', 'للمراهقين', 'Teens'], ['MA', 'للبالغين', 'Adults']];
const ALL = [...S, ...R, ...G], NAME = Object.fromEntries(ALL.map(x => [x[0], x]));
const ORIGINAL = R.map(x => x[0]);                 // حال AdMob قبل أي تغيير: المقيّدتان محظورتان وحدهما
const SAFE = ['sex', 'sexual_health', 'birth_control', 'dating', 'cosmetic', 'weight_loss', 'sensational', 'religion', ...ORIGINAL, 'g_swimwear', 'g_underwear'];
const STRICT = [...new Set([...SAFE, ...S.map(x => x[0])])];
const same = (a, b) => a.size === b.size && [...a].every(x => b.has(x));

const CSS = `
.af-row{display:flex;gap:10px;align-items:center;justify-content:space-between;flex-wrap:wrap}
p.af-t{margin:0;font-weight:700;font-size:17px;line-height:1.6}
p.af-n{margin:4px 0 0;color:var(--mute);font-size:14px;line-height:1.75}
p.af-n.care{color:#ffcf7a}:root[data-mode=light] p.af-n.care{color:#8a5a00}
.af-rate{display:grid;grid-template-columns:repeat(4,1fr);gap:6px;margin-top:8px}
.af-rate.five{grid-template-columns:repeat(5,1fr)}
.af-rate button,.af-pre button{min-height:52px;padding:6px 4px;border-radius:14px;border:1px solid var(--line);background:transparent;color:var(--ink);cursor:pointer;
  font:inherit;font-weight:700;font-size:15px;line-height:1.3;transition:transform .14s var(--ease-out),background .2s var(--ease-out),border-color .2s}
.af-rate small{display:block;font-weight:400;font-size:12px;color:var(--mute)}
.af-pre{display:grid;grid-template-columns:repeat(3,1fr);gap:6px;margin-top:8px}.af-pre button{font-size:14px}
.af-rate button[aria-pressed=true],.af-pre button[aria-pressed=true]{background:rgba(242,182,50,.2);border-color:var(--gold);color:var(--gold2)}
p.af-h{margin:20px 0 0;font-weight:700;color:var(--gold2);font-size:16px}
.af-list{display:grid;grid-template-columns:repeat(auto-fill,minmax(155px,1fr));gap:8px;margin-top:8px}
.af-c{display:flex;align-items:center;gap:9px;min-height:60px;padding:7px 10px;border-radius:14px;border:1px solid var(--line);background:transparent;color:var(--ink);
  cursor:pointer;font:inherit;text-align:start;transition:transform .14s var(--ease-out),background .22s var(--ease-out),border-color .22s}
.af-c:active,.af-rate button:active,.af-pre button:active{transform:scale(.97)}
.af-c i{flex-shrink:0;width:26px;height:26px;border-radius:50%;display:grid;place-items:center;background:rgba(34,197,94,.16);color:#7ef0a6;transition:transform .32s cubic-bezier(.34,1.56,.64,1),background .2s}
.af-c svg{width:14px;height:14px;fill:none;stroke:currentColor;stroke-width:3;stroke-linecap:round;stroke-linejoin:round}
.af-c .n{min-width:0;font-size:14.5px;font-weight:700;line-height:1.4}
.af-c small{display:block;font-weight:400;font-size:12px;line-height:1.4;color:var(--mute);overflow-wrap:anywhere}
.af-c[aria-pressed=true]{background:rgba(239,68,68,.13);border-color:rgba(239,68,68,.55)}
.af-c[aria-pressed=true] i{background:var(--bad);color:#fff;transform:rotate(90deg)}
.af-c[disabled]{cursor:default;opacity:.7}
:root[data-mode=light] .af-c i{color:#15803d}:root[data-mode=light] .af-c[aria-pressed=true] i{color:#fff}
.af-foot{position:sticky;bottom:calc(-18px - env(safe-area-inset-bottom));margin:16px -16px calc(-18px - env(safe-area-inset-bottom));padding:4px 16px calc(14px + env(safe-area-inset-bottom));background:#17100a;border-top:1px solid var(--line)}
:root[data-mode=light] .af-foot{background:#fffaf0}
.af-foot{display:grid;grid-template-columns:1fr 1fr;gap:10px;padding-top:12px}.af-foot .btn.block{margin:0}.af-foot .err{grid-column:1/-1;margin:0}.af-foot .err:empty{display:none}.af-foot a.btn{grid-column:1/-1}
.af-steps{margin:6px 0 0;padding-inline-start:22px;line-height:1.9;font-size:15px}
.af-do{list-style:none;margin:6px 0 0;padding:0}
.af-do li{padding:9px 0;border-top:1px solid rgba(242,182,50,.14);font-size:15px;line-height:1.6}.af-do li:first-child{border-top:0}
.af-do small{display:block;color:var(--mute);font-size:13px}
#afWrap .btn[href]{display:flex;align-items:center;justify-content:center;text-decoration:none}
@media (prefers-reduced-motion:reduce){.af-c i,.af-c,.af-rate button,.af-pre button{transition:none}}`;

window.AdsFilters = function (o) {
  const EN = o.lang === 'en', T = (ar, en) => EN ? en : ar;
  const mk = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const btn = (cls, text, fn) => { const b = mk('button', cls, text); b.type = 'button'; if (fn) b.onclick = fn; return b; };
  const icon = on => `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${on ? 'M6 6l12 12M18 6 6 18' : 'm5 13 4 4L19 7'}"/></svg>`;
  const en = id => { const b = mk('bdi', null, NAME[id][2]); b.dir = 'ltr'; return b; };
  const label = id => NAME[id][EN ? 2 : 1];
  const rateName = k => { const r = RATE.find(x => x[0] === k); return r[0] + ' · ' + r[EN ? 2 : 1]; };
  const nCat = n => EN ? n + (n === 1 ? ' category' : ' categories') : n === 1 ? 'فئة واحدة' : n === 2 ? 'فئتان' : n + ' ' + (n % 100 >= 3 && n % 100 <= 10 ? 'فئات' : 'فئة');

  if (!document.getElementById('afCss')) { const s = mk('style'); s.id = 'afCss'; s.textContent = CSS; document.head.append(s); }
  const wrap = mk('div', 'nt'); wrap.id = 'afWrap';
  const bg = mk('div', 'sheet-bg'), sh = mk('div', 'sheet'); sh.setAttribute('role', 'dialog'); sh.setAttribute('aria-modal', 'true'); sh.setAttribute('aria-labelledby', 'afTitle');
  wrap.append(bg, sh); document.body.append(wrap);
  let back = null;
  const close = () => { wrap.classList.remove('open'); if (back) { back.focus({ preventScroll: true }); back = null; } };
  const open = () => { if (!wrap.classList.contains('open')) back = document.activeElement; sh.scrollTop = 0; wrap.classList.add('open'); setTimeout(() => { const f = sh.querySelector('button,a'); f && f.focus({ preventScroll: true }); }, 60); };
  bg.onclick = close; addEventListener('keydown', e => { if (e.key === 'Escape') close(); });

  const ready = r => !!r && 'blocked' in r;                       // هل شُغّل filters.sql؟
  const known = a => (a || []).filter(id => NAME[id]);
  const base = () => o.base();                                    // صف الافتراضي
  const baseSet = () => new Set(known(base().blocked));
  // ما بقي تطبيقه في AdMob لهذا الصف
  function pending(r, isBase) {
    const up = isBase ? new Set() : baseSet(), want = new Set(known(r.blocked).filter(x => !up.has(x)));
    const done = r.blocked_done || (isBase ? ORIGINAL : []), had = new Set(known(done));
    const rate = r.rating && !done.includes('r:' + r.rating) ? r.rating : null;
    return { block: ALL.map(x => x[0]).filter(x => want.has(x) && !had.has(x)), allow: ALL.map(x => x[0]).filter(x => had.has(x) && !want.has(x) && !up.has(x)), rate,
      now: [...want, ...(r.rating ? ['r:' + r.rating] : [])] };
  }
  const left = p => p.block.length + p.allow.length + (p.rate ? 1 : 0);

  // ———— بطاقة الافتراضي ————
  function card(box) {
    box.classList.add('nt'); box.replaceChildren();
    const r = base(); if (!ready(r)) {
      box.append(mk('p', 'af-t', T('أنواع الإعلانات والحظر جاهزة', 'Ad types and blocking are ready')),
        mk('p', 'af-n', T('تظهر هنا بعد تشغيل كودها مرة واحدة في Supabase (الملف ads/sql/filters.sql).', 'They show here after their SQL is run once in Supabase.')));
      return;
    }
    const b = known(r.blocked), m = mk('div', 'meta');
    if (!r.blocked) {
      box.append(mk('p', 'af-t', T('لم تختر بعد ما يُحظر', 'You haven\'t chosen what to block yet')),
        mk('p', 'af-n', T('ابدأ من الوضع الافتراضي، ثم زد عليه أو أنقص منه.', 'Start from the default set, then add or remove.')));
      m.append(btn('link', T('اختر أنواع الإعلانات', 'Choose ad types'), () => edit(r, true))); box.append(m); return;
    }
    const p = pending(r, true), n = left(p);
    box.append(mk('p', 'af-t', T('المحظور: ', 'Blocked: ') + nCat(b.length)),
      mk('p', 'af-n', T('تقييم المحتوى ', 'Content rating ') + rateName(r.rating) + '. ' + (b.length ? b.slice(0, 4).map(label).join(T('، ', ', ')) + (b.length > 4 ? T(' وغيرها.', ' and more.') : '.') : '')));
    box.append(mk('p', 'af-n' + (n ? ' care' : ''), n ? T('بقي أن تطبّق اختيارك في صفحة AdMob.', 'Your choice still has to be applied on the AdMob page.') : T('أكّدتَ أن هذا كله مطبّق في AdMob.', 'You confirmed all of this is applied in AdMob.')));
    m.append(btn('link', T('غيّر الأنواع', 'Change types'), () => edit(r, true)));
    if (n) m.append(btn('link', T('خطوات التطبيق في AdMob', 'Steps in AdMob'), () => steps(r, true)));
    box.append(m);
  }
  // ———— سطر داخل بطاقة التطبيق ————
  function row(r) {
    const w = mk('div', 'nt'); if (!ready(base()) || !base().blocked || !ready(r)) return w;
    const up = baseSet(), extra = known(r.blocked).filter(x => !up.has(x)), n = left(pending(r, false));
    w.className = 'sw nt'; const l = mk('label', null, T('أنواع الإعلانات والحظر', 'Ad types and blocking'));
    l.append(mk('small', null, !extra.length && !r.rating ? T('مثل الافتراضي', 'Same as the default')
      : [r.rating && T('التقييم ', 'Rating ') + r.rating, extra.length && T('زيادة على الافتراضي: ', 'On top of the default: ') + nCat(extra.length), n && T('لم يُطبَّق في AdMob بعد', 'not applied in AdMob yet')].filter(Boolean).join(' · ')));
    const b = btn('link', T('غيّر', 'Change'), () => edit(r, false)); b.setAttribute('aria-label', T('غيّر أنواع إعلانات ', 'Change ad types of ') + r.name);
    w.append(l, b); return w;
  }

  // ———— الاختيار ————
  function edit(r, isBase) {
    if (o.locked && o.locked()) { o.toast(T('انتهت التجربة المجانية. اشترك شهريًا لتعديل الفلاتر', 'The free trial has ended. Subscribe to change filters'), true); return; }
    const up = isBase ? new Set() : baseSet();
    let rate = r.rating || (isBase ? 'G' : null);
    const sel = new Set(r.blocked ? known(r.blocked).filter(x => !up.has(x)) : isBase ? SAFE : []);
    sh.replaceChildren();
    const h = mk('h2', null, isBase ? T('الافتراضي لكل تطبيقاتك', 'Default for all your apps') : r.name); h.id = 'afTitle';
    sh.append(h, mk('p', null, isBase ? T('اضغط على النوع لتحظره أو تسمح به. الأحمر محظور، والأخضر مسموح.', 'Tap a type to block or allow it. Red is blocked, green is allowed.')
      : T('زد هنا ما تحظره في هذا التطبيق وحده. المحظور في الافتراضي يبقى محظورًا فيه.', 'Add what to block in this app only. What the default blocks stays blocked here.')));

    sh.append(mk('p', 'af-h', T('تقييم المحتوى الأقصى', 'Maximum content rating')));
    const rb = mk('div', 'af-rate' + (isBase ? '' : ' five')), opts = isBase ? RATE : [[null, 'الافتراضي', 'Default'], ...RATE];
    const paintRate = () => [...rb.children].forEach((b, i) => b.setAttribute('aria-pressed', String(opts[i][0] === rate)));
    for (const x of opts) { const b = btn('', x[0] || base().rating, () => { rate = x[0]; paintRate(); }); b.append(mk('small', null, x[EN ? 2 : 1])); rb.append(b); }
    paintRate(); sh.append(rb, mk('p', 'af-n', T('يصل إلى التطبيق من المفتاح مباشرة إن كان فيه ملف الربط الجديد. النسخ السابقة ثابتة على G.', 'Reaches the app straight from the switch if it has the new link file. Earlier builds stay on G.')));

    const chips = new Map(), pre = mk('div', 'af-pre');
    const presets = [[SAFE, 'الافتراضي', 'Default'], [ORIGINAL, 'أصل AdMob', 'AdMob original'], [STRICT, 'الأشد', 'Strictest']];
    const paint = () => {
      chips.forEach((b, id) => { const on = up.has(id) || sel.has(id); if (b.getAttribute('aria-pressed') !== String(on)) { b.setAttribute('aria-pressed', String(on)); b.firstChild.innerHTML = icon(on); } });
      [...pre.children].forEach((b, i) => b.setAttribute('aria-pressed', String(same(sel, new Set(presets[i][0])))));
    };
    if (isBase) {
      sh.append(mk('p', 'af-h', T('أوضاع جاهزة', 'Ready sets')));
      for (const p of presets) pre.append(btn('', p[EN ? 2 : 1], () => { sel.clear(); p[0].forEach(x => sel.add(x)); paint(); }));
      sh.append(pre);
    }
    const group = (title, note, list) => {
      sh.append(mk('p', 'af-h', title)); if (note) sh.append(mk('p', 'af-n', note));
      const g = mk('div', 'af-list');
      for (const x of list) {
        const id = x[0], b = btn('af-c'), n = mk('span', 'n', label(id)); b.append(mk('i'), n);
        if (!EN) { const s = mk('small'); s.append(en(id)); n.append(s); }
        if (up.has(id)) { b.disabled = true; n.append(mk('small', null, T('من الافتراضي', 'From the default'))); }
        b.onclick = () => { sel.has(id) ? sel.delete(id) : sel.add(id); paint(); };
        chips.set(id, b); g.append(b);
      }
      sh.append(g);
    };
    group(T('الفئات الحساسة', 'Sensitive categories'), null, S);
    group(T('الفئات المقيّدة', 'Restricted categories'), T('محظورة في AdMob من الأصل.', 'Blocked in AdMob from the start.'), R);
    group(T('الفئات العامة', 'General categories'), T('كل فئة عامة تحظرها تقلل الإعلانات المتاحة، ومعها الربح.', 'Each general category you block means fewer ads and lower earnings.'), G);
    paint();
    const foot = mk('div', 'af-foot'), err = mk('p', 'err'); err.setAttribute('role', 'alert');
    const save = btn('btn block', T('احفظ الاختيار', 'Save choice'), async () => {
      save.disabled = true; err.textContent = '';
      const next = { rating: rate, blocked: ALL.map(x => x[0]).filter(x => sel.has(x)), blocked_done: r.blocked_done || null };
      try { await o.save(r, isBase, next); Object.assign(r, next); o.changed(); left(pending(r, isBase)) ? steps(r, isBase, true) : (close(), o.toast(T('حُفظ الاختيار', 'Choice saved'))); }
      catch (e) { err.textContent = e.message; } finally { save.disabled = false; }
    });
    foot.append(err, save, btn('btn ghost block', T('إلغاء', 'Cancel'), close)); sh.append(foot); open();
  }

  // ———— ما بقي في AdMob ————
  function steps(r, isBase, saved) {
    const p = pending(r, isBase), num = !isBase && r.admob_app_id ? r.admob_app_id.split('~')[1] : '';
    sh.replaceChildren(); const h = mk('h2', null, saved ? T('حُفظ، وبقي تطبيقه في AdMob', 'Saved. Now apply it in AdMob') : T('تطبيق الاختيار في AdMob', 'Apply your choice in AdMob')); h.id = 'afTitle';
    sh.append(h, mk('p', null, T('لا تسمح جوجل بتغيير الفئات إلا من صفحتها. مرة واحدة تكفي، ولا يحتاج التطبيق إلى تحديث.', 'Google only lets you change categories on its own page. Once is enough, and the app needs no update.')));
    const ol = mk('ol', 'af-steps');
    (isBase ? [T('افتح صفحة الحظر من الزر أدناه.', 'Open the blocking page with the button below.')]
      : [T('افتح «' + r.name + '» في AdMob من الزر أدناه.', 'Open “' + r.name + '” in AdMob with the button below.'), T('اختر من قائمته: عناصر التحكّم بالحظر (Blocking controls).', 'Choose Blocking controls from its menu.')])
      .concat(T('غيّر ما في القائمة التالية، ثم ارجع واضغط «طبّقتها».', 'Change what is listed here, then come back and press “Applied”.')).forEach(t => ol.append(mk('li', null, t)));
    sh.append(ol);
    const part = (title, ids) => {
      if (!ids.length) return; sh.append(mk('p', 'af-h', title)); const ul = mk('ul', 'af-do');
      ids.forEach(id => { const li = mk('li', null, label(id)); const s = mk('small');
        s.append(id.startsWith('g_') ? T('الفئات العامة', 'General categories') : T('الفئات الحساسة', 'Sensitive categories')); if (!EN) s.append(' · ', en(id)); li.append(s); ul.append(li); });
      sh.append(ul);
    };
    if (p.rate) { sh.append(mk('p', 'af-h', T('تقييم محتوى الإعلان (Ad content rating)', 'Ad content rating'))); const ul = mk('ul', 'af-do'); ul.append(mk('li', null, rateName(p.rate))); sh.append(ul); }
    part(T('احظر', 'Block'), p.block); part(T('اسمح', 'Allow'), p.allow);
    const a = mk('a', 'btn block', T('افتح صفحة الحظر في AdMob', 'Open the AdMob page')); a.target = '_blank'; a.rel = 'noopener';
    a.href = isBase ? 'https://admob.google.com/v2/pubcontrols' : num ? 'https://admob.google.com/v2/apps/' + num + '/overview' : 'https://admob.google.com/v2/apps/list';
    const foot = mk('div', 'af-foot'), err = mk('p', 'err'); err.setAttribute('role', 'alert');
    const ok = btn('btn ghost block', T('طبّقتها في AdMob', 'Applied in AdMob'), async () => {
      ok.disabled = true; const next = { rating: r.rating, blocked: r.blocked || [], blocked_done: p.now };
      try { await o.save(r, isBase, next); Object.assign(r, next); o.changed(); close(); o.toast(T('سُجّل أنها مطبّقة في AdMob', 'Marked as applied in AdMob')); }
      catch (e) { err.textContent = e.message; } finally { ok.disabled = false; }
    });
    foot.append(err, a, ok, btn('btn ghost block', T('لاحقًا', 'Later'), close)); sh.append(foot); open();
  }
  return { card, row };
};
})();
