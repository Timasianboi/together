// Runs the real migration on PGlite (Postgres in WASM) with a minimal stub of Supabase's
// auth/storage schemas, then exercises pairing, RLS and the Shortcut ingest path.
// Usage: cd supabase/tests && npm install && npm test
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import { readFileSync, readdirSync } from 'node:fs';
import assert from 'node:assert/strict';

const db = new PGlite({ extensions: { pgcrypto } });

await db.exec(`
  create schema auth; create schema storage; create schema extensions;
  create role anon nologin; create role authenticated nologin; create role service_role nologin;
  grant usage on schema public, auth, storage, extensions to anon, authenticated;
  create table auth.users (id uuid primary key, email text, raw_user_meta_data jsonb);
  create function auth.uid() returns uuid language sql stable as
    $$ select nullif(current_setting('request.jwt.sub', true), '')::uuid $$;
  grant execute on function auth.uid() to anon, authenticated;
  create table storage.buckets (id text primary key, name text, public boolean);
  create table storage.objects (id serial primary key, bucket_id text, name text);
  create function storage.foldername(name text) returns text[] language sql as
    $$ select string_to_array(name, '/') $$;
  create publication supabase_realtime;
`);

const dir = new URL('../migrations/', import.meta.url);
for (const f of readdirSync(dir).sort()) await db.exec(readFileSync(new URL(f, dir), 'utf8'));

const TIM = '11111111-1111-1111-1111-111111111111';
const ANA = '22222222-2222-2222-2222-222222222222';
const EVE = '33333333-3333-3333-3333-333333333333';
for (const [id, name] of [[TIM, 'Tim'], [ANA, 'Ana'], [EVE, 'Eve']]) {
  await db.query(`insert into auth.users values ($1, $2, $3)`, [id, `${name}@x.com`, { display_name: name }]);
}

// Run a query as an authenticated user (or anon when uid is null), like PostgREST does.
async function as(uid, sql, params = []) {
  await db.exec(`reset role; select set_config('request.jwt.sub', '${uid ?? ''}', false);`);
  await db.exec(uid ? 'set role authenticated' : 'set role anon');
  try { return (await db.query(sql, params)).rows; } finally { await db.exec('reset role'); }
}
async function fails(promise, re) {
  await assert.rejects(promise, (e) => re.test(e.message), `expected error ${re}`);
}

// Signup trigger
assert.equal((await as(TIM, `select display_name from profiles`))[0].display_name, 'Tim');
assert.equal((await as(TIM, `select state from activity_status`))[0].state, 'paused');

// Before pairing nobody sees anyone else
assert.equal((await as(TIM, `select * from profiles`)).length, 1);

// Pairing: invite → lookup → reject → new invite → accept
let code = (await as(TIM, `select create_invite() c`))[0].c;
assert.match(code, /^[A-HJ-NP-Z2-9]{6}$/);
assert.equal((await as(TIM, `select * from lookup_invite($1)`, [code])).length, 0, 'own invite hidden');
assert.equal((await as(ANA, `select * from lookup_invite($1)`, [code.toLowerCase()]))[0].inviter_name, 'Tim');
await as(ANA, `select respond_invite($1, false)`, [code]);
await fails(as(ANA, `select respond_invite($1, true)`, [code]), /not found/);
code = (await as(TIM, `select create_invite() c`))[0].c;
await fails(as(TIM, `select respond_invite($1, true)`, [code]), /own invite/);
await as(ANA, `select respond_invite($1, true)`, [code]);
assert.equal((await as(TIM, `select * from profiles`)).length, 2, 'partner visible after pairing');
assert.equal((await as(EVE, `select * from profiles`)).length, 1, 'stranger sees only self');
assert.equal((await as(TIM, `select my_partner() p`))[0].p, ANA);
assert.equal((await as(EVE, `select my_partner() p`))[0].p, null);
await fails(as(EVE, `select _partner_of($1)`, [TIM]), /permission denied/, 'cannot look up other couples');

// Nobody can join an existing couple
const eveCode = (await as(EVE, `select create_invite() c`))[0].c;
await fails(as(ANA, `select respond_invite($1, true)`, [eveCode]), /already paired/);
await fails(as(TIM, `select create_invite()`), /already paired/);

// Column privileges: cannot hijack couples or settings
await fails(as(TIM, `update couples set user_b = $1`, [EVE]), /permission denied/);
await fails(as(TIM, `update user_settings set sharing_enabled = true`), /permission denied/);
await fails(as(TIM, `insert into activity_status (user_id) values ($1)`, [EVE]), /permission denied/);
await as(TIM, `update couples set together_since = '2024-02-14'`);

// Shortcut ingest
const token = (await as(TIM, `select rotate_ingest_token() t`))[0].t;
const report = async (r, t = token) => (await as(null, `select report_activity($1, $2) r`, [t, r]))[0].r;
await fails(report('tiktok open', 'x'.repeat(48)), /invalid device token/);
assert.equal(await report('tiktok open'), 'ignored: sharing is paused');
await as(TIM, `select set_sharing(true)`);
assert.equal(await report('TikTok Open'), 'ok: using TikTok');
assert.equal(await report('netflix open'), 'ignored: netflix is not a monitored app');
await fails(report('tiktok dance'), /report must look like/);
assert.equal(await report('instagram open'), 'ok: using Instagram');
assert.equal(await report('tiktok close'), 'ignored: tiktok is not the current app', 'out-of-order close');
assert.equal(await report('close'), 'ignored: just switched apps', 'generic close racing an open');
assert.equal(await report('instagram close'), 'ok: closed Instagram');

let st = (await as(ANA, `select * from activity_status where user_id = $1`, [TIM]))[0];
assert.equal(st.state, 'idle');
assert.equal((await as(ANA, `select * from activity_events where user_id = $1`, [TIM])).length, 3);
assert.equal((await as(EVE, `select * from activity_status where user_id = $1`, [TIM])).length, 0);

// Widget snapshot
await report('youtube open');
const snap = (await as(null, `select widget_snapshot($1) s`, [token]))[0].s;
assert.equal(snap.me.app_name, 'YouTube');
assert.equal(snap.partner.name, 'Ana');
assert.equal(snap.together_since, '2024-02-14');

// Pausing clears the live status
await as(TIM, `select set_sharing(false)`);
st = (await as(ANA, `select * from activity_status where user_id = $1`, [TIM]))[0];
assert.equal(st.state, 'paused');
assert.equal(st.app_name, null);

// Partner cannot delete my history; I can
await as(ANA, `delete from activity_events where user_id = $1`, [TIM]);
assert.equal((await as(TIM, `select * from activity_events`)).length, 4);
await as(TIM, `delete from activity_events where user_id = $1`, [TIM]);
assert.equal((await as(TIM, `select * from activity_events`)).length, 0);

// Old token stops working after rotation
await as(TIM, `select rotate_ingest_token()`);
await fails(report('youtube open'), /invalid device token/);

// App-list changes are logged for the partner and can't be hidden
await as(TIM, `update user_settings set apps = (select jsonb_agg(e) from jsonb_array_elements(apps) e where e->>'key' <> 'instagram')
  || '[{"key":"bereal","name":"BeReal","emoji":"📷"}]'::jsonb where user_id = $1`, [TIM]);
let changes = await as(ANA, `select app_name, change from settings_changes where user_id = $1 order by app_name`, [TIM]);
assert.deepEqual(changes, [{ app_name: 'BeReal', change: 'added' }, { app_name: 'Instagram', change: 'removed' }]);
await as(TIM, `update user_settings set notify_partner_active = true where user_id = $1`, [TIM]);
assert.equal((await as(TIM, `select * from settings_changes`)).length, 2, 'other settings are not logged');
await fails(as(TIM, `delete from settings_changes`), /permission denied/);
await fails(as(TIM, `update settings_changes set change = 'added'`), /permission denied/);
await fails(as(TIM, `insert into settings_changes (user_id, app_key, app_name, change) values ($1, 'x', 'x', 'added')`, [ANA]), /permission denied/);
await fails(as(TIM, `select _log_app_changes()`), /permission denied|trigger functions/);
assert.equal((await as(EVE, `select * from settings_changes`)).length, 0, 'outsiders see nothing');
assert.equal((await as(null, `select count(*)::int n from settings_changes`).catch(() => [{ n: 0 }]))[0].n, 0, 'anon sees nothing');

// Partner password reset: Tim makes a code for Ana; only the service role can redeem it
async function redeem(email, code) {
  await db.exec('set role service_role');
  try { return (await db.query('select public._redeem_reset_code($1, $2) u', [email, code])).rows[0].u; } finally { await db.exec('reset role'); }
}
let rcode = (await as(TIM, `select create_partner_reset_code() c`))[0].c;
assert.match(rcode, /^[A-HJ-NP-Z2-9]{8}$/);
await fails(as(EVE, `select create_partner_reset_code()`), /not paired/);
await fails(as(null, `select create_partner_reset_code()`), /permission denied/);
await fails(as(ANA, `select _redeem_reset_code('Ana@x.com', $1)`, [rcode]), /permission denied/);
await fails(as(TIM, `select * from password_resets`), /permission denied/);
assert.equal(await redeem('Tim@x.com', rcode), null, 'code only works for the partner it was made for');
assert.equal(await redeem('nobody@x.com', rcode), null, 'unknown email');
assert.equal(await redeem('Ana@x.com', 'WRONG234'), null, 'wrong code');
assert.equal(await redeem(' ana@X.com ', rcode.toLowerCase()), ANA, 'right code, case/space-insensitive');
assert.equal(await redeem('Ana@x.com', rcode), null, 'single use');
rcode = (await as(TIM, `select create_partner_reset_code() c`))[0].c;
for (let i = 0; i < 5; i++) await redeem('Ana@x.com', 'WRONG234');
assert.equal(await redeem('Ana@x.com', rcode), null, 'burnt after 5 wrong tries');
rcode = (await as(TIM, `select create_partner_reset_code() c`))[0].c;
await db.exec(`update password_resets set expires_at = now() - interval '1 second'`);
assert.equal(await redeem('Ana@x.com', rcode), null, 'expired');

// Disconnect removes access both ways
await as(ANA, `select disconnect_partner()`);
assert.equal((await as(TIM, `select * from profiles`)).length, 1);
assert.equal((await as(ANA, `select * from activity_status`)).length, 1);
assert.equal((await as(ANA, `select * from settings_changes`)).length, 0, 'ex-partner loses the change log');
await fails(as(ANA, `select create_partner_reset_code()`), /not paired/);

// Internal helpers aren't callable by clients
await fails(as(null, `select _person_json($1)`, [TIM]), /permission denied/);
await fails(as(TIM, `select _user_for_token('x')`), /permission denied/);

console.log('All migration tests passed ✓');
