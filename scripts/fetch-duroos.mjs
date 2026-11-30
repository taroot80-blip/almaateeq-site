// يجمع فهرس الدروس الصوتية (الكتاب ← الدورة ← الأستاذ ← الدروس) ويكتبه في data/duroos.json
// يعمل على Node 20 بلا أي حزم إضافية. التشغيل: node scripts/fetch-duroos.mjs
import { mkdir, writeFile } from 'node:fs/promises';

const SRC = process.env.DUROOS_SRC || 'https://howza.net';
const API = `${SRC}/wp-json/wp/v2`;
const OUT = process.env.DUROOS_OUT || 'apps/hawza-university/duroos.json';
const BOOKS_ROOT = 'تصنيف-بحسب-اسماء-الكتب';
const TEACHERS_ROOT = 'teachers';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function get(url, asText = false, tries = 4) {
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetch(url, { headers: { 'User-Agent': 'Mozilla/5.0 (duroos-index)' } });
      if (r.status === 400 || r.status === 404) return null;
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      return asText ? await r.text() : await r.json();
    } catch (e) {
      if (i === tries - 1) throw e;
      await sleep(2000 * (i + 1));
    }
  }
  return null;
}

async function all(path) {
  const out = [];
  for (let p = 1; ; p++) {
    const sep = path.includes('?') ? '&' : '?';
    const d = await get(`${API}/${path}${sep}per_page=100&page=${p}`);
    if (!d || !d.length) break;
    out.push(...d);
    if (d.length < 100) break;
    await sleep(300);
  }
  return out;
}

function decode(s = '') {
  return s
    .replace(/<[^>]+>/g, '')
    .replace(/&#x([0-9a-f]+);/gi, (_, h) => String.fromCodePoint(parseInt(h, 16)))
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
    .replace(/&nbsp;/g, ' ')
    .replace(/&quot;/g, '"')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&')
    .replace(/\s+/g, ' ')
    .trim();
}

function slugOf(c) {
  try { return decodeURIComponent(c.slug); } catch { return c.slug; }
}

function audioLinks(html, base) {
  const set = new Set();
  const re = /["']([^"'\s<>]+?\.(?:mp3|m4a|ogg|wav))(?:\?[^"']*)?["']/gi;
  let m;
  while ((m = re.exec(html || ''))) {
    try { set.add(new URL(m[1].replace(/&amp;/g, '&').replace(/\\\//g, '/'), base).href); } catch { /* رابط غير صالح */ }
  }
  return [...set];
}

function pack(urls) {
  const dir = urls[0].slice(0, urls[0].lastIndexOf('/') + 1);
  if (urls.every((u) => u.startsWith(dir))) return { base: dir, files: urls.map((u) => u.slice(dir.length)) };
  return { base: '', files: urls };
}

const cats = await all('categories?_fields=id,name,slug,parent');
const byId = new Map(cats.map((c) => [c.id, c]));
const booksRoot = cats.find((c) => slugOf(c) === BOOKS_ROOT)?.id;
const teachersRoot = cats.find((c) => slugOf(c) === TEACHERS_ROOT)?.id;
console.log(`التصنيفات: ${cats.length} | جذر الكتب: ${booksRoot} | جذر الأساتذة: ${teachersRoot}`);

const posts = await all('posts?_fields=id,link,title,categories,content');
console.log(`المنشورات: ${posts.length}`);

const books = new Map();
let lessons = 0, skipped = 0, failed = 0;

for (const p of posts) {
  const title = decode(p.title?.rendered);
  let urls = audioLinks(p.content?.rendered, p.link);
  if (!urls.length) {
    try {
      urls = audioLinks(await get(p.link, true), p.link);
      await sleep(250);
    } catch (e) {
      failed++;
      console.warn(`تعذّر: ${title} (${e.message})`);
      continue;
    }
  }
  if (!urls.length) { skipped++; continue; }

  const pc = (p.categories || []).map((id) => byId.get(id)).filter(Boolean);
  const book = pc.find((c) => c.parent === booksRoot);
  const teacherCat = pc.find((c) => c.parent === teachersRoot);
  const fromTitle = title.split(/\s[–—-]\s/);
  const teacher = decode(teacherCat?.name) || (fromTitle.length > 1 ? fromTitle.at(-1) : '');
  const tags = pc
    .filter((c) => c !== book && c !== teacherCat && c.id !== booksRoot && c.id !== teachersRoot)
    .map((c) => decode(c.name));

  const name = decode(book?.name) || 'متفرقات';
  if (!books.has(name)) books.set(name, []);
  books.get(name).push({ id: p.id, title, teacher, tags, count: urls.length, ...pack(urls) });
  lessons += urls.length;
}

const ar = (a, b) => a.localeCompare(b, 'ar');
const data = {
  updated: new Date().toISOString().slice(0, 10),
  totals: { books: books.size, courses: [...books.values()].reduce((n, c) => n + c.length, 0), lessons },
  books: [...books.entries()]
    .sort((a, b) => ar(a[0], b[0]))
    .map(([name, courses]) => ({ name, courses: courses.sort((a, b) => ar(a.title, b.title)) })),
};

await mkdir(OUT.slice(0, OUT.lastIndexOf('/')) || '.', { recursive: true });
await writeFile(OUT, JSON.stringify(data));
console.log(`تم: ${data.totals.books} كتابًا، ${data.totals.courses} دورة، ${lessons} درسًا | بلا صوت: ${skipped} | تعذّر: ${failed}`);
if (!lessons) process.exit(1);
