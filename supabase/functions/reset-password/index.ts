// Partner-assisted password reset. The app (signed out) POSTs {email, code, password}; if the code
// was made by that person's current partner (see create_partner_reset_code), the password is set.
// Runs with the project's secret key, which exists only here on the server, never in the app.
// verify_jwt is off (supabase/config.jsonc) because the caller is signed out.
import "@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "@supabase/supabase-js";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

function secretKey(): string {
  const keys = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (keys) {
    const parsed = JSON.parse(keys) as Record<string, string>;
    return parsed["default"] ?? Object.values(parsed)[0];
  }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; // legacy projects
}

export default {
  async fetch(req: Request): Promise<Response> {
    if (req.method === "OPTIONS") return new Response(null, { headers: cors });
    if (req.method !== "POST") return reply(405, { error: "Use POST" });

    const body = await req.json().catch(() => null);
    const email = typeof body?.email === "string" ? body.email.trim() : "";
    const code = typeof body?.code === "string" ? body.code.trim() : "";
    const password = typeof body?.password === "string" ? body.password : "";
    if (!email || !code) return reply(400, { error: "Enter your email and the code from your partner." });
    if (password.length < 8) return reply(400, { error: "The new password needs at least 8 characters." });
    if (password.length > 72) return reply(400, { error: "That password is too long (72 characters max)." });

    const admin = createClient(Deno.env.get("SUPABASE_URL")!, secretKey(), {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userId, error } = await admin.rpc("_redeem_reset_code", { p_email: email, p_code: code });
    if (error) {
      console.error("redeem failed", error.message);
      return reply(500, { error: "Something went wrong. Try again in a moment." });
    }
    // Same message for unknown email, wrong, expired or used code: don't reveal which.
    if (!userId) return reply(400, { error: "That code doesn't match. Codes last 15 minutes and work once." });

    const { error: updateError } = await admin.auth.admin.updateUserById(userId as string, { password });
    if (updateError) {
      console.error("password update failed", updateError.message);
      return reply(400, { error: updateError.message });
    }
    return reply(200, { ok: true });
  },
};
