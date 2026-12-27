// Glow Fitness: asks the Moyasar gateway itself whether a payment was really made, then marks the order. The card number never comes here.
// Secrets (Edge Functions > Secrets): MOYASAR_SECRET_KEY = sk_test_... or sk_live_... ; MOYASAR_WEBHOOK_SECRET = the word chosen for the webhook
const U = Deno.env.get("SUPABASE_URL")!, SK = (Deno.env.get("MOYASAR_SECRET_KEY") || "").trim(), WH = (Deno.env.get("MOYASAR_WEBHOOK_SECRET") || "").trim();
const KEY = (() => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}"); if (k.default) return k.default as string; } catch (_) { /* none */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; })();
// النطاق الجديد، والقديم لأن تطبيق أندرويد المنشور ما زال يفتحه
const ORIGINS = ["https://glowfitness.app", "https://www.glowfitness.app", "https://www.almaateeq.com"];
const H = { "Access-Control-Allow-Origin": "https://glowfitness.app", "Access-Control-Allow-Headers": "apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS", "Content-Type": "application/json" };
const out = (s: number, r: string) => new Response(JSON.stringify({ r }), { status: s, headers: H });
const rpc = async (f: string, a: unknown) => { const r = await fetch(`${U}/rest/v1/rpc/${f}`, { method: "POST", headers: { apikey: KEY, ...(KEY.startsWith("sb_") ? {} : { Authorization: `Bearer ${KEY}` }), "Content-Type": "application/json" }, body: JSON.stringify(a) }); if (!r.ok) throw new Error(f + r.status); const t = await r.text(); return t ? JSON.parse(t) : null; };
const handle = async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: H });
  if (req.method !== "POST") return out(405, "method");
  if (!SK) return out(503, "nokey");
  try {
    const b = await req.json(), hook = typeof b.secret_token === "string";
    if (hook && (!WH || b.secret_token !== WH)) return out(403, "denied");
    if (hook && !/^payment_/.test(String(b.type))) return out(200, "ignored");
    const id = String((hook ? b.data?.id : b.id) || "");
    if (!/^[0-9a-f-]{36}$/i.test(id)) return out(400, "id");
    const r = await fetch(`https://api.moyasar.com/v1/payments/${id}`, { headers: { Authorization: "Basic " + btoa(SK + ":") } });
    if (r.status === 401) return out(503, "nokey");
    if (!r.ok) return out(404, "gone");
    const p = await r.json(), t = String(p.metadata?.order || "");
    if (!/^[0-9a-f]{36}$/.test(t) || (!hook && t !== b.t)) return out(400, "order");
    const o = await rpc("pay_check", { t });
    if (!o) return out(404, "order");
    if (o.status === "paid") return out(200, "paid");
    if (!SK.startsWith(`sk_${o.mode}_`)) return out(409, "mode");
    if (p.status === "initiated") return out(200, "pending");
    // the amount and the currency must be exactly those of the plan
    const ok = p.status === "paid" && p.currency === "SAR" && Number(p.amount) === Math.round(Number(o.price) * 100);
    return out(200, await rpc("pay_finish", { t, pid: id, ok, src: String(p.source?.company || "card").toLowerCase() }));
  } catch (_) { return out(500, "error"); }
};
Deno.serve(async (req) => { const r = await handle(req), o = req.headers.get("Origin") || ""; r.headers.set("Access-Control-Allow-Origin", ORIGINS.includes(o) ? o : ORIGINS[0]); r.headers.set("Vary", "Origin"); return r; });
