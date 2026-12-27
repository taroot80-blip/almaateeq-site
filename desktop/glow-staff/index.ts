// Glow Fitness: creates a staff login, changes its password, or deletes it. Only an owner may call it: the database checks her own session
const U = Deno.env.get("SUPABASE_URL")!;
// the new secret key when the project has one, so the old keys can be switched off later
const KEY = (() => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}"); if (k.default) return k.default as string; } catch (_) { /* none */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; })();
// النطاق الجديد، والقديم لأن تطبيق أندرويد المنشور ما زال يفتحه
const ORIGINS = ["https://glowfitness.app", "https://www.glowfitness.app", "https://www.almaateeq.com"];
const H = { "Access-Control-Allow-Origin": "https://glowfitness.app", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS", "Content-Type": "application/json" };
const out = (s: number, r: string) => new Response(JSON.stringify({ r }), { status: s, headers: H });
const handle = async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: H });
  if (req.method !== "POST") return out(405, "method");
  const auth = req.headers.get("Authorization") || "", pub = req.headers.get("apikey") || "";
  // deno-lint-ignore no-explicit-any
  const rpc = async (f: string, a: any = {}) => { const r = await fetch(`${U}/rest/v1/rpc/${f}`, { method: "POST", headers: { apikey: pub, Authorization: auth, "Content-Type": "application/json" }, body: JSON.stringify(a) }); if (!r.ok) throw new Error(f); const t = await r.text(); return t ? JSON.parse(t) : null; };
  const admin = (p: string, method: string, b?: unknown) => fetch(`${U}/auth/v1/admin/users${p}`, { method, headers: { apikey: KEY, Authorization: `Bearer ${KEY}`, "Content-Type": "application/json" }, body: b ? JSON.stringify(b) : undefined });
  try {
    if ((await rpc("is_owner")) !== true) return out(403, "denied");
    const { op, usr, name, pass } = await req.json(), user = String(usr || "").toLowerCase();
    if (!/^[a-z0-9][a-z0-9._-]{2,29}$/.test(user)) return out(400, "user");
    if (op !== "del" && (typeof pass !== "string" || pass.length < 8 || pass.length > 72)) return out(400, "pass");
    if (op === "add") {
      if (String(name || "").trim().length < 2) return out(400, "name");
      const r = await admin("", "POST", { email: `${user}@staff.glowfitness.app`, password: pass, email_confirm: true });
      if (!r.ok) return out(r.status === 422 ? 409 : 502, r.status === 422 ? "taken" : "auth");
      const { id } = await r.json();
      try { if ((await rpc("staff_put", { usr: user, nm: name, on_: true })) !== true) throw 0; } catch (_) { await admin(`/${id}`, "DELETE"); return out(400, "name"); }
      return out(200, "ok");
    }
    // the owner's own sign-in name: the database ties it to the caller, so it can never touch another owner
    if (op === "boss") {
      if (pass.length < 10) return out(400, "pass10");
      const cur = await rpc("boss_id");
      if (cur && cur.user === user && cur.id) { const ok = (await admin(`/${cur.id}`, "PUT", { password: pass })).ok; return out(ok ? 200 : 502, ok ? "ok" : "auth"); }
      const r = await admin("", "POST", { email: `${user}@staff.glowfitness.app`, password: pass, email_confirm: true });
      if (!r.ok) return out(r.status === 422 ? 409 : 502, r.status === 422 ? "taken" : "auth");
      const { id } = await r.json();
      try { if ((await rpc("boss_put", { usr: user })) !== true) throw 0; } catch (_) { await admin(`/${id}`, "DELETE"); return out(400, "taken"); }
      if (cur && cur.id) await admin(`/${cur.id}`, "DELETE");
      return out(200, "ok");
    }
    const id = await rpc("staff_uid", { usr: user });
    if (op === "pass") { if (!id) return out(404, "gone"); const ok = (await admin(`/${id}`, "PUT", { password: pass })).ok; return out(ok ? 200 : 502, ok ? "ok" : "auth"); }
    if (op === "del") { await rpc("staff_del", { usr: user }); if (id && !(await admin(`/${id}`, "DELETE")).ok) return out(502, "auth"); return out(200, "ok"); }
    return out(400, "op");
  } catch (_) { return out(403, "denied"); }
};
Deno.serve(async (req) => { const r = await handle(req), o = req.headers.get("Origin") || ""; r.headers.set("Access-Control-Allow-Origin", ORIGINS.includes(o) ? o : ORIGINS[0]); r.headers.set("Vary", "Origin"); return r; });
