// One-link activity reports for iOS Shortcuts automations:
//   GET https://<ref>.supabase.co/functions/v1/report?key=<device key>&do=tiktok+open
// `do` is "<app> open", "<app> close" or "close". The function only forwards to the
// report_activity RPC (which validates the device key, the monitored-apps list and the
// pause switch) using the public key, so it can do nothing the RPC doesn't already allow.
// verify_jwt is off (supabase/config.jsonc) because Shortcuts sends no auth headers.
import "@supabase/functions-js/edge-runtime.d.ts";

function publishableKey(): string {
  const keys = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
  if (keys) {
    const parsed = JSON.parse(keys) as Record<string, string>;
    return parsed["default"] ?? Object.values(parsed)[0];
  }
  return Deno.env.get("SUPABASE_ANON_KEY")!; // legacy projects
}

const reply = (status: number, text: string) =>
  new Response(text, { status, headers: { "Content-Type": "text/plain; charset=utf-8" } });

export default {
  async fetch(req: Request): Promise<Response> {
    const url = new URL(req.url);
    const key = url.searchParams.get("key");
    const action = url.searchParams.get("do");
    // `app` is filled in by Shortcuts' "Shortcut Input" in a single multi-app automation, e.g. "TikTok".
    const appName = url.searchParams.get("app");
    if (!key || !action) return reply(400, "Use ?key=<device key>&do=open|close&app=<app name>");
    const appKey = appName?.toLowerCase().replace(/[^a-z0-9]/g, "") ?? ""; // same rule as MonitoredApp.keyFor
    if (appName !== null) console.log(`report app=${JSON.stringify(appName)} do=${action}`);
    let report = action;
    if (action === "open" || action === "close") {
      if (appKey) report = `${appKey} ${action}`;
      else if (action === "open") return reply(400, "No app name received from Shortcuts");
    }

    const apikey = publishableKey();
    const res = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/report_activity`, {
      method: "POST",
      headers: { apikey, "Content-Type": "application/json" },
      body: JSON.stringify({ p_token: key, p_report: report }),
    });
    const body = await res.json().catch(() => null);
    if (!res.ok) return reply(res.status === 500 ? 502 : 400, body?.message ?? "report failed");
    return reply(200, String(body));
  },
};
