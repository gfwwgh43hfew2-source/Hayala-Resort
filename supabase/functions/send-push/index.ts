import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2.45.4";
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-push-secret" };
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const reply = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { ...cors, "Content-Type": "application/json" } });
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  let { data: cfg } = await db.from("push_config").select("*").eq("id", 1).single();
  if (!cfg) return reply({ error: "no config" }, 500);
  const server = req.headers.get("x-push-secret") === cfg.secret;
  let onlyUser: string | null = null;
  if (!server) {
    const token = (req.headers.get("authorization") || "").replace("Bearer ", "");
    const { data } = await db.auth.getUser(token);
    if (!data?.user) return reply({ error: "unauthorized" }, 401);
    onlyUser = data.user.id;
  }
  if (!cfg.public_key) {
    const k = webpush.generateVAPIDKeys();
    await db.from("push_config").update({ public_key: k.publicKey, private_key: k.privateKey }).eq("id", 1).is("public_key", null);
    ({ data: cfg } = await db.from("push_config").select("*").eq("id", 1).single());
  }
  const body = await req.json().catch(() => ({}));
  if (body.init) return reply({ ready: true });
  // المستخدم العادي يرسل لنفسه إشعاراً تجريبياً فقط
  const msg = onlyUser ? { title: "منتجع حيالة", body: "تم تفعيل الإشعارات على هذا الجهاز", url: "index.html" } : body;
  const { data: active } = await db.from("profiles").select("id").eq("status", "active");
  const ids = (active || []).map((p) => p.id).filter((id) => !onlyUser || id === onlyUser);
  const { data: subs } = await db.from("push_subscriptions").select("*").in("user_id", ids);
  webpush.setVapidDetails("https://zwuvcblrrrriuylajvba.supabase.co", cfg.public_key, cfg.private_key);
  let sent = 0;
  for (const s of subs || []) {
    try {
      await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, JSON.stringify(msg), { urgency: "high" });
      sent++;
    } catch (e) {
      const code = (e as { statusCode?: number }).statusCode;
      if (code === 404 || code === 410) await db.from("push_subscriptions").delete().eq("endpoint", s.endpoint);
    }
  }
  return reply({ sent });
});
