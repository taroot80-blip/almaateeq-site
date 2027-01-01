// Glow Fitness: asks the Moyasar gateway itself what really happened to a payment, then tells the database. The card number never comes here, and nothing about a card is logged.
// Secrets (Edge Functions > Secrets): MOYASAR_SECRET_KEY = sk_test_... or sk_live_... ; MOYASAR_WEBHOOK_SECRET = the word chosen for the webhook
// Three callers: the payer's page {t, id} or {t} (looks the order up at the gateway), and the gateway's own webhook. All three only trigger a question to the gateway: what they claim is never believed.
const U = Deno.env.get("SUPABASE_URL")!, SK = (Deno.env.get("MOYASAR_SECRET_KEY") || "").trim(), WH = (Deno.env.get("MOYASAR_WEBHOOK_SECRET") || "").trim();
const API = "https://api.moyasar.com/v1/payments";
const KEY = (() => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}"); if (k.default) return k.default as string; } catch (_) { /* none */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; })();
// النطاق الجديد، والقديم لأن تطبيق أندرويد المنشور ما زال يفتحه
const ORIGINS = ["https://glowfitness.app", "https://www.glowfitness.app", "https://www.almaateeq.com"];
const H = { "Access-Control-Allow-Origin": "https://glowfitness.app", "Access-Control-Allow-Headers": "apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS", "Content-Type": "application/json" };
const out = (s: number, r: string) => new Response(JSON.stringify({ r }), { status: s, headers: H });
const rpc = async (f: string, a: unknown) => { const r = await fetch(`${U}/rest/v1/rpc/${f}`, { method: "POST", headers: { apikey: KEY, ...(KEY.startsWith("sb_") ? {} : { Authorization: `Bearer ${KEY}` }), "Content-Type": "application/json" }, body: JSON.stringify(a), signal: AbortSignal.timeout(9000) }); if (!r.ok) throw new Error(f + r.status); const t = await r.text(); return t ? JSON.parse(t) : null; };
const ask = (q: string) => fetch(API + q, { headers: { Authorization: "Basic " + btoa(SK + ":") }, signal: AbortSignal.timeout(9000) });
// deno-lint-ignore no-explicit-any
type Pay = any;
const orderOf = (p: Pay) => String(p?.metadata?.order || "");
// only what the order needs is passed on: no holder name, no card digits
const sync = (t: string, p: Pay, live: boolean) => rpc("pay_sync", { t, p: { id: String(p.id), status: String(p.status), amount: Number(p.amount), refunded: Number(p.refunded || 0), currency: String(p.currency), src: String(p.source?.company || p.source?.type || "card"), msg: p.status === "failed" ? String(p.source?.message || "").replace(/\d{4,}/g, "") : null, live } });
const handle = async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: H });
  if (req.method !== "POST") return out(405, "method");
  if (!SK) return out(503, "nokey");
  try {
    const b = await req.json(), hook = typeof b.secret_token === "string";
    if (hook && (!WH || b.secret_token !== WH)) return out(403, "denied");
    if (hook && b.type === "webhook_verification") { await rpc("pay_hook", { code: String(b.data?.verification_code || "") }); return out(200, "code"); }
    if (hook && !/^payment_/.test(String(b.type))) return out(200, "ignored");
    const id = String((hook ? b.data?.id : b.id) || "");
    if (id ? !/^[0-9a-f-]{36}$/i.test(id) : hook) return out(hook ? 200 : 400, "id");
    if (!hook && !/^[0-9a-f]{36}$/.test(String(b.t || ""))) return out(400, "order");

    let list: Pay[], t = String(b.t || "");
    if (id) {
      const r = await ask("/" + id);
      if (r.status === 401) return out(503, "nokey");
      if (r.status === 404) return out(hook ? 200 : 404, "gone");
      if (!r.ok) return out(502, "gateway");
      const p = await r.json(); if (!hook && orderOf(p) !== t) return out(400, "order");
      t = orderOf(p); list = [p];
      if (!/^[0-9a-f]{36}$/.test(t)) return out(hook ? 200 : 400, "order");   // دفعة من غير المنصة، كرابط أنشأته الإدارة في ميسر
    } else list = [];
    const o = await rpc("pay_check", { t });
    if (!o) return out(hook ? 200 : 404, "order");
    if (!SK.startsWith(`sk_${o.mode}_`)) return out(hook ? 200 : 409, "mode");
    if (!id) {
      const r = await ask("?metadata[order]=" + t);
      if (!r.ok) return out(r.status === 401 ? 503 : 502, r.status === 401 ? "nokey" : "gateway");
      list = ((await r.json()).payments || []).filter((p: Pay) => orderOf(p) === t).sort((x: Pay, y: Pay) => String(x.created_at || "").localeCompare(String(y.created_at || "")));   // الأقدم أولًا
      if (!list.length) return out(200, o.status === "paid" ? "paid" : "none");
    }
    const live = SK.startsWith("sk_live_"), got: string[] = [];
    for (const p of list) got.push(await sync(t, p, live));
    // نجاح واحد يكفي. وإلا فآخر محاولة هي الجواب
    return out(200, got.includes("paid") ? "paid" : got.includes("review") ? "review" : got[got.length - 1]);
  } catch (e) { console.error("glow-pay", e instanceof Error ? e.name + " " + e.message.slice(0, 60) : "error"); return out(500, "error"); }
};
Deno.serve(async (req) => { const r = await handle(req), o = req.headers.get("Origin") || ""; r.headers.set("Access-Control-Allow-Origin", ORIGINS.includes(o) ? o : ORIGINS[0]); r.headers.set("Vary", "Origin"); return r; });
