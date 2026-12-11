// مفتاح الإعلانات: التحقق من اشتراك Google Play وتفعيل الخطة الكاملة.
// يحتاج متغيرًا واحدًا: PLAY_LICENSE_KEY (مفتاح الترخيص العام من Play Console، وهو ليس سرًّا).
import { createClient } from "npm:@supabase/supabase-js@2";

const PACKAGE = "com.almaateeq.miftah";
const PRODUCT = "miftah_pro";
const DAYS = 35;
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const out = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

let keyP: Promise<CryptoKey> | null = null;
function licenseKey(b64: string) {
  if (!keyP) {
    const der = Uint8Array.from(atob(b64.replace(/\s+/g, "")), (c) => c.charCodeAt(0));
    keyP = crypto.subtle.importKey("spki", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-1" }, false, ["verify"]);
  }
  return keyP;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return out(405, { ok: false, error: "method" });
  const lic = Deno.env.get("PLAY_LICENSE_KEY");
  if (!lic) return out(503, { ok: false, error: "server_not_ready" });

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const jwt = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
  const { data: { user } } = await admin.auth.getUser(jwt);
  if (!user) return out(401, { ok: false, error: "signed_out" });

  let body: { purchases?: { json: string; signature: string }[] };
  try { body = await req.json(); } catch { return out(400, { ok: false, error: "bad_body" }); }
  const key = await licenseKey(lic);

  for (const p of body.purchases || []) {
    if (typeof p?.json !== "string" || typeof p?.signature !== "string") continue;
    let sig: Uint8Array;
    try { sig = Uint8Array.from(atob(p.signature), (c) => c.charCodeAt(0)); } catch { continue; }
    const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, sig, new TextEncoder().encode(p.json));
    if (!valid) continue;
    let d: Record<string, unknown>;
    try { d = JSON.parse(p.json); } catch { continue; }
    if (d.packageName !== PACKAGE || d.productId !== PRODUCT) continue;
    if (d.purchaseState !== 0) continue;
    if (d.obfuscatedAccountId !== user.id) continue;
    if (d.autoRenewing === false && Number(d.purchaseTime) + DAYS * 864e5 < Date.now()) continue;

    const until = new Date(Date.now() + DAYS * 864e5).toISOString();
    const { error } = await admin.from("mf_accounts")
      .upsert({ owner: user.id, plan: "pro", plan_until: until }, { onConflict: "owner" });
    if (error) return out(500, { ok: false, error: "db" });
    return out(200, { ok: true, plan_until: until });
  }
  return out(402, { ok: false, error: "no_valid_purchase" });
});
