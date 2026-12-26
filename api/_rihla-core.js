// رحلة الجبيل المعاتيقية: منطق التسجيل والصلاحيات (بلا شبكة ولا تخزين، ليسهل اختباره)
// crypt تُمرَّر من الخادم: { rand(), hash(pass, salt), eq(a, b), sign(secret, text), sha(text) }
(function (root, make) {
  if (typeof module === 'object' && module.exports) module.exports = make();
  else root.RihlaCore = make();
})(typeof self !== 'undefined' ? self : this, function () {
  const DAY = 864e5, SESSION = 120 * DAY, LOCK_AFTER = 5, LOCK_FOR = 10 * 60e3, MAX_USERS = 600;
  const KINDS = ['m', 'f', 'boy', 'girl', 'worker', 'maid', 'guest'];
  const PAY = ['none', 'cash', 'transfer'];

  class Stop extends Error { constructor(code, msg) { super(msg); this.code = code; } }
  const stop = (code, msg) => { throw new Stop(code, msg); };

  const digits = s => String(s == null ? '' : s)
    .replace(/[٠-٩]/g, d => d.charCodeAt(0) - 0x660).replace(/[۰-۹]/g, d => d.charCodeAt(0) - 0x6f0);
  const text = (s, max) => String(s == null ? '' : s).replace(/[\u0000-\u001f\u200e\u200f\u202a-\u202e\u2066-\u2069]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max);

  function phone(raw) {
    let p = digits(raw).replace(/[^\d+]/g, '');
    if (p.startsWith('+')) p = p.slice(1); else if (p.startsWith('00')) p = p.slice(2);
    else if (/^05\d{8}$/.test(p)) p = '966' + p.slice(1);
    else if (/^5\d{8}$/.test(p)) p = '966' + p;
    else if (/^[2569]\d{7}$/.test(p)) p = '965' + p;
    if (p.startsWith('9660')) p = '966' + p.slice(4);
    return /^[1-9]\d{9,14}$/.test(p) ? p : '';
  }
  const email = raw => { const e = text(raw, 120).toLowerCase(); return /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(e) ? e : ''; };
  // الدخول برقم الهاتف وحده؛ والحسابات التي سُجّلت بالبريد أول يوم تدخل برقمها
  const owns = (u, id) => u.login === id || (u.login.includes('@') && u.phone === id);
  const date = s => (/^\d{4}-\d{2}-\d{2}$/.test(s || '') && !isNaN(Date.parse(s)) ? s : '');
  const time = s => (/^([01]\d|2[0-3]):[0-5]\d$/.test(s || '') ? s : '');

  const fresh = secret => ({
    v: 1, secret,
    trip: { name: 'رحلة الجبيل المعاتيقية', edition: 1, dest: 'الجبيل', map: '', date: '', time: '', payee: '', note: '', open: true, child: 15, period: 'annual' },
    users: {}, fams: {}, archive: [],
  });

  function cleanFamily(f, old, now, owner) {
    f = f || {};
    const out = {
      fam: text(f.fam, 60), head: text(f.head, 60), phone: owner.phone, phone2: phone(f.phone2), email: email(f.email),
      members: (Array.isArray(f.members) ? f.members : []).slice(0, 40).map(m => ({ name: text(m && m.name, 60), age: digits(m && m.age).trim(), sex: m && KINDS.includes(m.sex) ? m.sex : '' })),
      cars: (Array.isArray(f.cars) ? f.cars : []).slice(0, 8).map(c => text(c, 50)).filter(Boolean),
      point: text(f.point, 80), date: date(f.date), time: time(f.time),
      pay: { how: PAY.includes(f.pay && f.pay.how) ? f.pay.how : 'none', amount: 0, to: text(f.pay && f.pay.to, 60), ok: false },
      at: now,
    };
    if (!out.fam) stop('fam', 'اكتب اسم العائلة.');
    if (!out.head) stop('head', 'اكتب اسم المسؤول عن العائلة.');
    if (!out.phone2) stop('phone2', 'اكتب هاتفًا احتياطيًا صحيحًا، مثل 05XXXXXXXX أو مع رمز الدولة.');
    if (out.phone2 === out.phone) stop('phone2', 'الهاتف الاحتياطي يكون رقمًا آخر غير رقمك الأساسي.');
    if (text(f.email, 120) && !out.email) stop('email', 'البريد غير صحيح. صححه أو اتركه فارغًا.');
    if (!out.members.length) stop('members', 'أضف فردًا واحدًا على الأقل.');
    out.members = out.members.map((m, i) => {
      if (!m.name) stop('members', `اكتب اسم الفرد رقم ${i + 1}، أو احذف سطره.`);
      if (!m.sex) stop('members', `اختر صفة ${m.name}: ذكر، أنثى، ولد، بنت، عامل، خادمة أو ضيف.`);
      if (!/^\d{1,3}$/.test(m.age) || +m.age > 120) stop('members', `اكتب عمر ${m.name} بالسنوات (صفر لمن دون السنة).`);
      return { name: m.name, sex: m.sex, age: +m.age };
    });
    if (!out.cars.length) stop('cars', 'اكتب نوع السيارة.');
    if (!out.point) stop('point', 'اكتب نقطة الانطلاق.');
    if (!out.date) stop('date', 'اختر يوم الانطلاق.');
    if (!out.time) stop('time', 'اختر وقت الانطلاق.');
    const a = digits(f.pay && f.pay.amount).replace(/[٫,]/g, '.').trim();
    if (a && !/^\d{1,7}(\.\d{1,2})?$/.test(a)) stop('amount', 'اكتب المبلغ أرقامًا فقط.');
    out.pay.amount = a ? +a : 0;
    if (out.pay.how !== 'none') {
      if (!out.pay.amount) stop('amount', 'اكتب المبلغ الذي دفعتموه.');
      if (!out.pay.to) stop('to', 'اكتب اسم من استلم المبلغ.');
      // تأكيد الاستلام يبقى ما لم يتغير شيء في الدفع
      const p = old && !old.stale && old.pay;
      out.pay.ok = !!(p && p.ok && p.amount === out.pay.amount && p.to === out.pay.to && p.how === out.pay.how);
    }
    return out;
  }

  const isAdmin = u => !!u && u.role === 'admin' && u.status === 'approved';
  const pubUser = u => ({ id: u.id, name: u.name, login: u.login, phone: u.phone, role: u.role, status: u.status, at: u.at });
  // ما تراه العوائل عن غيرها: بلا أعمار ولا مبالغ
  const pubFam = (id, f) => ({ id, fam: f.fam, head: f.head, phone: f.phone, names: f.members.map(m => m.name), cars: f.cars, point: f.point, date: f.date, time: f.time });

  function count(members, child) {
    const n = { all: members.length, men: 0, women: 0, boys: 0, girls: 0, workers: 0, maids: 0, guests: 0, unset: 0 };
    const own = { boy: 'boys', girl: 'girls', worker: 'workers', maid: 'maids', guest: 'guests' };
    for (const m of members) n[own[m.sex] || (!m.sex ? 'unset' : m.age < child ? (m.sex === 'm' ? 'boys' : 'girls') : (m.sex === 'm' ? 'men' : 'women'))]++;
    return n;
  }

  function view(db, me) {
    if (!db.trip.child) db.trip.child = 15;
    if (!db.trip.period) db.trip.period = 'annual';
    const out = { me: pubUser(me), trip: db.trip, mine: db.fams[me.id] || null };
    if (me.status !== 'approved') return out;
    const live = Object.entries(db.fams).filter(([id, f]) => !f.stale && db.users[id] && db.users[id].status === 'approved');
    out.fams = live.map(([id, f]) => pubFam(id, f));
    out.stats = count(live.flatMap(([, f]) => f.members), db.trip.child);
    if (isAdmin(me)) {
      out.admin = {
        users: Object.values(db.users).map(pubUser),
        fams: Object.fromEntries(Object.entries(db.fams)),
        archive: db.archive.map(a => ({ edition: a.trip.edition, name: a.trip.name, date: a.trip.date, period: a.trip.period, fams: Object.keys(a.fams).length, people: Object.values(a.fams).reduce((n, f) => n + f.members.length, 0) })),
      };
    }
    return out;
  }

  const issue = (db, u, now, c) => { const b = `${u.id}.${u.ver}.${now + SESSION}`; return `${b}.${c.sign(db.secret, b)}`; };
  function who(db, token, now, c) {
    const p = String(token || '').split('.');
    if (p.length !== 4 || !c.eq(p[3], c.sign(db.secret, p.slice(0, 3).join('.')))) return null;
    const u = Object.prototype.hasOwnProperty.call(db.users, p[0]) ? db.users[p[0]] : null;
    return u && String(u.ver) === p[1] && +p[2] > now ? u : null;
  }
  const setPass = async (u, pass, c) => {
    if (String(pass || '').length < 6) stop('pass', 'كلمة السر ستة أحرف أو أرقام على الأقل.');
    if (String(pass).length > 200) stop('pass', 'كلمة السر أطول من اللازم.');
    u.salt = c.rand(); u.hash = await c.hash(String(pass), u.salt);
  };

  // يعيد { save, body }؛ ويرمي Stop برسالة تُعرض للمستخدم
  async function handle(db, q, c, now) {
    const a = String(q.action || '');

    if (a === 'register') {
      const id = phone(q.login);
      if (!text(q.name, 60)) stop('name', 'اكتب اسمك الكامل.');
      if (!id) stop('login', 'اكتب رقم هاتف صحيحًا، مثل 05XXXXXXXX أو مع رمز الدولة.');
      const all = Object.values(db.users);
      if (all.some(u => owns(u, id))) stop('login', 'هذا الرقم مسجَّل من قبل. اختر «دخول».');
      if (all.length >= MAX_USERS) stop('full', 'اكتمل عدد الحسابات. راجع إدارة الرحلة.');
      const u = { id: c.rand().slice(0, 12), login: id, name: text(q.name, 60), phone: id, role: 'member', status: 'pending', ver: 1, at: now };
      await setPass(u, q.pass, c);
      db.users[u.id] = u;
      return { save: true, body: { token: issue(db, u, now, c), ...view(db, u) } };
    }

    if (a === 'login') {
      const id = phone(q.login), u = id && Object.values(db.users).find(x => owns(x, id));
      const wrong = 'البيانات غير مطابقة. تأكد من رقم الهاتف وكلمة السر.';
      if (!u) stop('login', wrong);
      if (u.lock > now) stop('locked', 'محاولات كثيرة خاطئة. حاول بعد عشر دقائق.');
      if (!c.eq(await c.hash(String(q.pass || ''), u.salt), u.hash)) {
        u.fails = (u.fails || 0) + 1;
        if (u.fails >= LOCK_AFTER) { u.fails = 0; u.lock = now + LOCK_FOR; }
        return { save: true, error: { code: 'login', msg: wrong } };
      }
      const dirty = !!(u.fails || u.lock); delete u.fails; delete u.lock;
      return { save: dirty, body: { token: issue(db, u, now, c), ...view(db, u) } };
    }

    // كل ما بعد هذا لمن سجّل دخوله فقط: لا ضيوف
    const me = who(db, q.token, now, c);
    if (!me) stop('auth', 'سجّل دخولك أولًا.');
    if (me.status === 'rejected') stop('rejected', 'لم يُعتمد هذا الحساب. راجع إدارة الرحلة.');
    const done = (save, extra) => ({ save, body: { ...view(db, me), ...extra } });

    if (a === 'load') return done(false);
    if (a === 'password') {
      if (!c.eq(await c.hash(String(q.old || ''), me.salt), me.hash)) stop('old', 'كلمة السر الحالية غير صحيحة.');
      await setPass(me, q.pass, c); me.ver++;
      return done(true, { token: issue(db, me, now, c) });
    }
    if (a === 'claim') {
      if (!c.eq(c.sha(text(q.code, 80)), c.adminHash)) stop('code', 'رمز الإدارة غير صحيح.');
      me.role = 'admin'; me.status = 'approved';
      return done(true);
    }
    if (a === 'family') {
      const id = isAdmin(me) && q.id ? String(q.id) : me.id;
      if (!Object.prototype.hasOwnProperty.call(db.users, id)) stop('id', 'الحساب غير موجود.');
      if (!db.trip.open && !isAdmin(me)) stop('closed', 'أُغلق التسجيل. راجع إدارة الرحلة لأي تعديل.');
      db.fams[id] = cleanFamily(q.family, db.fams[id], now, db.users[id]);
      return done(true);
    }
    if (a === 'withdraw') {
      if (!db.trip.open && !isAdmin(me)) stop('closed', 'أُغلق التسجيل. راجع إدارة الرحلة.');
      delete db.fams[me.id];
      return done(true);
    }

    if (!isAdmin(me)) stop('admin', 'هذا الإجراء للإدارة فقط.');
    if (a === 'trip') {
      const t = q.trip || {};
      const map = text(t.map, 300);
      if (map && !/^https:\/\/[^\s"'<>]+$/.test(map)) stop('map', 'رابط الموقع يبدأ بـ https://');
      if (!text(t.name, 80)) stop('tname', 'اكتب اسم الرحلة.');
      const child = +digits(t.child);
      if (!(child >= 5 && child <= 21 && Number.isInteger(child))) stop('child', 'اكتب سن الأطفال رقمًا بين 5 و21.');
      Object.assign(db.trip, { child, period: t.period === 'half' ? 'half' : 'annual', name: text(t.name, 80), dest: text(t.dest, 100), map, date: date(t.date), time: time(t.time), payee: text(t.payee, 60), note: text(t.note, 600), open: !!t.open });
      return done(true);
    }
    if (a === 'newtrip') {
      db.archive.push({ trip: { ...db.trip }, fams: Object.fromEntries(Object.entries(db.fams).filter(([, f]) => !f.stale)), at: now });
      db.archive = db.archive.slice(-10);
      Object.assign(db.trip, { edition: db.trip.edition + 1, date: '', time: '', note: '', open: true });
      for (const f of Object.values(db.fams)) { f.stale = true; f.date = ''; f.time = ''; f.pay = { how: 'none', amount: 0, to: '', ok: false }; }
      return done(true);
    }
    const u = Object.prototype.hasOwnProperty.call(db.users, String(q.id)) ? db.users[q.id] : null;
    if (!u) stop('id', 'الحساب غير موجود.');
    if (a === 'received') {
      const f = db.fams[u.id];
      if (!f || f.pay.how === 'none') stop('pay', 'لم تسجّل هذه العائلة دفعًا بعد.');
      f.pay.ok = !!q.ok;
      return done(true);
    }
    if (u.id === me.id) stop('self', 'لا يمكنك تغيير حسابك أنت من هنا.');
    if (a === 'approve') { u.status = 'approved'; return done(true); }
    if (a === 'reject') { u.status = 'rejected'; u.role = 'member'; return done(true); }
    if (a === 'role') { if (u.status !== 'approved') stop('id', 'اعتمد الحساب أولًا.'); u.role = q.admin ? 'admin' : 'member'; return done(true); }
    if (a === 'remove') { delete db.users[u.id]; delete db.fams[u.id]; return done(true); }
    if (a === 'reset') {
      const temp = String(parseInt(c.rand().slice(0, 12), 16)).slice(-8).padStart(8, '0');
      await setPass(u, temp, c); u.ver++; delete u.lock; delete u.fails;
      return done(true, { temp });
    }
    stop('action', 'طلب غير معروف.');
  }
  return { handle, fresh, phone, email, count, Stop };
});
