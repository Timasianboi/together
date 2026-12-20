// Runs assets/scriptable/together_widget.js against a minimal mock of Scriptable's API.
// Usage: node tool/scriptable_widget_test.mjs
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';

const source = readFileSync(new URL('../assets/scriptable/together_widget.js', import.meta.url), 'utf8');

function makeEnv({ family, response, status = 200, throws = false, cache = null }) {
  const texts = [];
  class El { constructor() { this.children = []; } }
  class Stack extends El {
    addStack() { const s = new Stack(); this.children.push(s); return s; }
    addText(t) { const e = new El(); e.text = t; texts.push(t); e.centerAlignText = () => {}; this.children.push(e); return e; }
    addImage(img) { const e = new El(); e.image = img; this.children.push(e); return e; }
    addSpacer() {}
    layoutVertically() {} layoutHorizontally() {} centerAlignContent() {} setPadding() {}
  }
  class ListWidget extends Stack { async presentMedium() { this.presented = true; } }
  class Color { constructor(hex, a = 1) { this.hex = hex; this.a = a; } static dynamic(l) { return l; } static white() { return new Color('#fff'); } }
  const Font = new Proxy(function () {}, { get: () => () => ({}), construct: () => ({}) });
  class Size { constructor(w, h) { this.w = w; this.h = h; } }
  class LinearGradient {}
  const files = new Map(cache ? [['/docs/together-snapshot.json', JSON.stringify(cache)]] : []);
  const FileManager = { local: () => ({
    documentsDirectory: () => '/docs', joinPath: (a, b) => `${a}/${b}`,
    fileExists: (p) => files.has(p), readString: (p) => files.get(p), writeString: (p, s) => files.set(p, s),
  }) };
  const requests = [];
  class Request {
    constructor(url) { this.url = url; requests.push(this); }
    async loadJSON() { if (throws) throw new Error('offline'); this.response = { statusCode: status }; return response; }
    async loadImage() { return { img: this.url }; }
  }
  let set = null;
  const Script = { setWidget: (w) => (set = w), complete: () => {} };
  const config = { widgetFamily: family, runsInWidget: true };
  return { globals: { ListWidget, Color, Font, Size, LinearGradient, FileManager, Request, Script, config }, texts, requests, files, widget: () => set };
}

async function run(opts) {
  const env = makeEnv(opts);
  const code = source.replace('__SUPABASE_URL__', 'https://x.supabase.co').replace('__SUPABASE_KEY__', 'k').replace('__DEVICE_TOKEN__', 't'.repeat(48));
  const AsyncFunction = (async () => {}).constructor;
  await new AsyncFunction(...Object.keys(env.globals), code)(...Object.values(env.globals));
  return env;
}

const iso = (minsAgo) => new Date(Date.now() - minsAgo * 60000).toISOString();
const snap = {
  together_since: '2024-02-14',
  me: { name: 'Tim', state: 'idle', app_name: 'Safari', app_emoji: '🧭', updated_at: iso(2), last_active_at: iso(2) },
  partner: { name: 'Ana Maria', avatar_url: 'https://x/a.jpg', state: 'active', app_name: 'TikTok', app_emoji: '🎵', app_color: '#111111', updated_at: iso(1), last_active_at: iso(1) },
};

let env = await run({ family: 'small', response: snap });
assert.ok(env.widget(), 'widget set');
assert.ok(env.texts.includes('Ana') && env.texts.includes('Using TikTok'));
assert.equal(env.requests[0].url, 'https://x.supabase.co/rest/v1/rpc/widget_snapshot');
assert.equal(env.requests[0].method, 'POST');
assert.deepEqual(JSON.parse(env.requests[0].body), { p_token: 't'.repeat(48) });
assert.equal(env.requests[0].headers.apikey, 'k');

env = await run({ family: 'medium', response: snap });
assert.ok(env.texts.includes('Using TikTok') && env.texts.includes('Was on Safari'));

env = await run({ family: 'large', response: { ...snap, partner: { ...snap.partner, updated_at: iso(120) } } });
assert.ok(env.texts.includes('Opened TikTok 2h ago'), 'stale shown as outdated');
assert.ok(env.texts.includes('days together') && env.texts.some((t) => /^\d+$/.test(t)));

env = await run({ family: 'medium', throws: true, cache: snap });
assert.ok(env.texts.includes('Offline · showing last update'), 'falls back to cache');

env = await run({ family: 'medium', response: { message: 'invalid device token' }, status: 400 });
assert.ok(env.texts.some((t) => t.startsWith("Couldn't reach Together")), 'error message');

env = await run({ family: 'medium', response: { ...snap, partner: null } });
assert.ok(env.texts.includes('Connect with your partner in Together'));

console.log('Scriptable widget tests passed ✓');
