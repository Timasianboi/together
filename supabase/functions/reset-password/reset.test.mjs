// Runs index.ts under Node (22.18+) with Deno.env and the Supabase client mocked.
// Run: node supabase/functions/reset-password/reset.test.mjs
import { readFileSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import assert from "node:assert/strict";

const calls = [];
let redeemResult = { data: "user-1", error: null };
globalThis.__mockCreateClient = (url, key) => {
  calls.push({ createClient: [url, key] });
  return {
    rpc: async (fn, args) => { calls.push({ rpc: fn, args }); return redeemResult; },
    auth: { admin: { updateUserById: async (id, attrs) => { calls.push({ update: id, attrs }); return { error: null }; } } },
  };
};
const tmp = join(tmpdir(), "together-reset-under-test.ts");
writeFileSync(tmp, readFileSync(new URL("./index.ts", import.meta.url), "utf8")
  .replace(/^import "@supabase\/functions-js.*$/m, "")
  .replace(/^import \{ createClient \} from "@supabase\/supabase-js";$/m, "const createClient = globalThis.__mockCreateClient;"));
const mod = await import(pathToFileURL(tmp).href);
rmSync(tmp);
globalThis.Deno = { env: { get: (k) => ({ SUPABASE_URL: "https://proj.supabase.co",
  SUPABASE_SECRET_KEYS: JSON.stringify({ default: "sb_secret_test" }) })[k] } };
console.error = () => {};

const post = async (body, method = "POST") => {
  calls.length = 0;
  const r = await mod.default.fetch(new Request("https://x/functions/v1/reset-password", {
    method, body: method === "POST" ? JSON.stringify(body) : undefined, headers: { "Content-Type": "application/json" } }));
  return { status: r.status, body: method === "OPTIONS" ? null : await r.json(), cors: r.headers.get("access-control-allow-origin") };
};

// CORS preflight for the web app
assert.equal((await post(null, "OPTIONS")).cors, "*");
// Validation happens before touching the database
assert.equal((await post({ email: "a@x.com", code: "ABCDEFGH", password: "short" })).status, 400);
assert.equal(calls.length, 0);
assert.equal((await post({ email: "", code: "ABCDEFGH", password: "longenough" })).status, 400);
assert.equal((await post({ email: "a@x.com", code: "ABCDEFGH", password: "x".repeat(73) })).status, 400);
// Happy path: redeem with the secret key, then set the password for the returned user
let r = await post({ email: " ana@x.com ", code: " abcdefgh ", password: "newpassword1" });
assert.equal(r.status, 200);
assert.deepEqual(calls[0], { createClient: ["https://proj.supabase.co", "sb_secret_test"] });
assert.deepEqual(calls[1], { rpc: "_redeem_reset_code", args: { p_email: "ana@x.com", p_code: "abcdefgh" } });
assert.deepEqual(calls[2], { update: "user-1", attrs: { password: "newpassword1" } });
// Wrong/expired code: generic message, no password change
redeemResult = { data: null, error: null };
r = await post({ email: "ana@x.com", code: "WRONGXXX", password: "newpassword1" });
assert.equal(r.status, 400);
assert.match(r.body.error, /doesn't match/);
assert.ok(!calls.some((c) => c.update));
// Database error: no password change, no internal details leaked
redeemResult = { data: null, error: { message: "internal detail" } };
r = await post({ email: "ana@x.com", code: "ABCDEFGH", password: "newpassword1" });
assert.equal(r.status, 500);
assert.doesNotMatch(r.body.error, /internal detail/);
assert.ok(!calls.some((c) => c.update));
process.stdout.write("reset-password function: all checks passed\n");
