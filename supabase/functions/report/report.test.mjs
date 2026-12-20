// Runs index.ts under Node with Deno.env and fetch mocked; checks what each link forwards to report_activity.
// Run (Node 22.18+): node supabase/functions/report/report.test.mjs
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";

import { writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
const tmp = join(tmpdir(), "together-report-under-test.ts"); // Node strips the TypeScript types itself
writeFileSync(tmp, readFileSync(new URL("./index.ts", import.meta.url), "utf8").replace(/^import .*$/m, ""));
const mod = await import(pathToFileURL(tmp).href);
rmSync(tmp);

globalThis.Deno = { env: { get: (k) => ({ SUPABASE_URL: "https://proj.supabase.co",
  SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: "sb_publishable_test" }) })[k] } };
let sent;
globalThis.fetch = async (url, init) => { sent = { url, headers: init.headers, body: JSON.parse(init.body) };
  return new Response(JSON.stringify("ok"), { status: 200 }); };
console.log = () => {};

const call = async (qs) => { sent = undefined; const r = await mod.default.fetch(new Request("https://x/functions/v1/report?" + qs));
  return { status: r.status, text: await r.text(), report: sent?.body.p_report }; };

// Existing links (per-app and bare close) are forwarded unchanged.
assert.equal((await call("key=K&do=tiktok+open")).report, "tiktok open");
assert.equal((await call("key=K&do=tiktok%20close")).report, "tiktok close");
assert.equal((await call("key=K&do=close")).report, "close");
// New multi-app links: Shortcut Input appended after app=.
assert.equal((await call("key=K&do=open&app=TikTok")).report, "tiktok open");
assert.equal((await call("key=K&do=close&app=TikTok")).report, "tiktok close");
assert.equal((await call("key=K&do=open&app=WhatsApp%20Messenger")).report, "whatsappmessenger open");
assert.equal((await call("key=K&do=open&app=You+Tube")).report, "youtube open");       // '+' decodes to space, stripped
assert.equal((await call("key=K&do=open&app=Caf%C3%A9")).report, "caf open");          // non-ASCII stripped, never crashes
assert.equal((await call("key=K&do=open&app=%27%3B+drop+table")).report, "droptable open"); // only [a-z0-9] reaches SQL
// Empty Shortcut Input: open is refused (nothing sent), close falls back to a generic close.
let r = await call("key=K&do=open&app=");
assert.equal(r.status, 400); assert.equal(r.report, undefined);
assert.equal((await call("key=K&do=close&app=")).report, "close");
// Missing params: refused, nothing sent.
assert.equal((await call("do=open&app=TikTok")).status, 400);
// Only the publishable key is used, and the device key goes in the body, not the URL.
await call("key=K&do=open&app=TikTok");
assert.equal(sent.headers.apikey, "sb_publishable_test");
assert.equal(sent.url, "https://proj.supabase.co/rest/v1/rpc/report_activity");
assert.deepEqual(sent.body, { p_token: "K", p_report: "tiktok open" });
process.stdout.write("report function: all checks passed\n");
