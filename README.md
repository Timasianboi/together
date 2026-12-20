# Together ♡

A private app for two consenting partners to see which of their chosen apps the other is using right now — with a Home Screen widget, history, and a pause button that actually stops collection.

**Runs 100% free:** Supabase free tier + GitHub Pages + Apple's Shortcuts app + Scriptable (free widget app). No Apple Developer account, no Mac.

```
together/
├── supabase/
│   ├── migrations/…_init.sql        schema, RLS, pairing + ingest RPCs, realtime, avatars bucket
│   └── tests/migration.test.mjs     runs the migration on real Postgres (PGlite) and checks RLS/pairing/ingest
├── app/                             Flutter app → installable web app (iOS native code kept for later)
│   ├── lib/core/                    config, theme, presence logic (live vs. outdated)
│   ├── lib/services/                TogetherStore (Supabase + Realtime)
│   ├── lib/features/auth|pairing|dashboard|activity|settings|widgets
│   ├── lib/shared/widgets/          cards, avatars, app badges, status dot
│   ├── assets/scriptable/           Home Screen widget script for Scriptable (small/medium/large)
│   ├── tool/scriptable_widget_test.mjs  tests the widget script against a mock of Scriptable
│   ├── web/                         PWA manifest, icons, iOS Home Screen tags
│   └── ios/                         optional native app + WidgetKit widget (needs paid Apple account)
├── .github/workflows/deploy-web.yml free hosting on GitHub Pages
└── codemagic.yaml                   optional: native build → TestFlight
```

## How activity detection works (and what iOS does not allow)

iOS does **not** let any app see which app is in the foreground. Screen Time's DeviceActivity APIs only hand usage *thresholds* to a sandboxed extension that cannot send data off the device, and they require a special Apple entitlement. Anything claiming live, unrestricted monitoring on iOS is not telling the truth.

The legitimate, user-controlled signal is **Shortcuts Personal Automations**: "When *TikTok* is opened / closed → run a shortcut". Since iOS 17 these can **Run Immediately** with no prompt.

1. Each automation runs one action, **Get Contents of URL**, with a link Together gives you, e.g. `…/functions/v1/report?key=<device key>&do=tiktok+open`. It never opens Together, so TikTok stays on screen. The `report` Edge Function (`supabase/functions/report`) just forwards to the `report_activity` database function.
2. You add one "Is Opened" automation per app, plus a single "Is Closed" automation that covers all your apps.
3. The server ignores apps not in your monitored list, ignores everything while sharing is paused, and handles out-of-order events when you switch apps.

The limits are shown honestly:
- Only apps you added automations for are detected, and iOS occasionally skips or delays an automation.
- An "active" status older than 30 minutes is shown as **Outdated** ("Opened YouTube 2h ago").
- The Scriptable widget refreshes on iOS's schedule (roughly every 5–15 minutes, sometimes longer) and marks old data as outdated.
- No notifications when your partner becomes active (that needs native push or web push; see "Later").

## Setup (all free, about 20 minutes)

### 1. Supabase
1. Create a free project at supabase.com.
2. **SQL Editor** → paste all of `supabase/migrations/20261220000000_init.sql` → Run.
3. **Authentication → Sign In / Providers → Email**: turn **off** "Confirm email".
4. **Project Settings → API Keys**: copy the **Project URL** and the **publishable** (or legacy *anon*) key. Never use the `service_role` / secret key anywhere; nothing needs it.

Free-tier note: Supabase pauses a project after 7 days with no activity. Your Shortcuts reports count as activity. If it ever pauses, click **Restore** in the dashboard.

### 2. Host the app on GitHub Pages
1. Create a GitHub account if you don't have one, then a **public** repository named `together`. GitHub Pages is free for public repos. The code contains no secrets, since the publishable key is public by design.
2. Push the contents of this `together/` folder to it (branch `main`).
3. Repo → **Settings → Secrets and variables → Actions → Variables** → add `SUPABASE_URL` and `SUPABASE_ANON_KEY`.
4. Repo → **Settings → Pages** → Source: **GitHub Actions**.
5. **Actions** tab → "Deploy web app" runs on every push (tests → build → publish). Your app lives at `https://<your-username>.github.io/together/`.

Want the repo private? Use Cloudflare Pages instead (free with private repos): build command `cd app && flutter build web --release --dart-define=SUPABASE_URL=… --dart-define=SUPABASE_ANON_KEY=…`, output `app/build/web`, and remove `--base-href` because it's served at the root.

### 3. On both iPhones
1. Open the app URL in **Safari** → Share → **Add to Home Screen**. From now on, open Together from that icon. It runs full screen and remembers your login.
2. Create accounts. One taps **Create invite code**, the other enters it and taps **Accept**.
3. Each taps **Start sharing** and agrees to the consent sheet. Sharing is off until you do.
4. **Settings → Shortcuts & widget setup**: create a device key, then for each app copy its link into an "Is Opened" automation, plus one "Is Closed" automation for all apps with the close link. Tap **Test**.
5. Widget: install **Scriptable** (free), tap **Copy widget script**, paste it into a new Scriptable script named `Together`, then add a Scriptable widget (small/medium/large) and pick that script.

Once you're both signed up, you can turn off **Authentication → Allow new users to sign up** in Supabase, so nobody else who finds the URL can create an account. Strangers can never see your data either way, because of RLS.

## Develop on Windows

```powershell
cd app
copy env.example.json env.json   # fill in URL + key
flutter run -d chrome --dart-define-from-file=env.json   # the real app
flutter run -d chrome -t lib/dev/preview.dart             # design preview with sample data
flutter test; node tool/scriptable_widget_test.mjs
```
Database tests: `cd supabase/tests && npm install && npm test`.

## Privacy model

- Exactly two people per couple, enforced server-side under a lock. RLS lets you read only your own and your partner's rows. A stranger sees nothing.
- Clients can't write status or history tables directly. Only `report_activity` can, with a per-device key stored as a SHA-256 hash, and it records nothing while sharing is paused.
- Pausing wipes the live status immediately, so your partner sees "Sharing paused", never a frozen "Currently using".
- Collected: app name, open/close, time. Never screenshots, message contents, passwords or location.
- Delete your whole history any time (Settings → Privacy). Disconnecting removes access both ways instantly. Making a new device key revokes the old one; copy the widget script again afterwards.

## Later (optional)

- **Native iOS app + WidgetKit widget**: already written (`app/ios/`, `codemagic.yaml`). It needs the $99/yr Apple Developer Program. Steps: create an App Group and two App IDs (`com.you.together` and `com.you.together.TogetherWidget`) with App Groups enabled, create the app in App Store Connect, add an App Store Connect API key and the variables listed in `codemagic.yaml` to Codemagic, then run the "iOS → TestFlight" workflow.
- **Notifications when your partner becomes active**: web push (iOS 16.4+ Home Screen apps) or APNs, sent from a Supabase Edge Function.
