-- Together ♡ — initial schema.
-- Run once in the Supabase SQL editor (or `supabase db push`).
-- Everything a client can do goes through RLS or a SECURITY DEFINER function below;
-- the service-role key is never needed by the app, the widget or the Shortcuts.

create extension if not exists pgcrypto with schema extensions;

-- ───────────────────────── tables ─────────────────────────

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 40),
  avatar_url text,
  created_at timestamptz not null default now()
);

-- Exactly two people per couple, and nobody in two couples (enforced in respond_invite under a lock).
create table public.couples (
  id uuid primary key default gen_random_uuid(),
  user_a uuid not null unique references public.profiles (id) on delete cascade,
  user_b uuid not null unique references public.profiles (id) on delete cascade,
  together_since date,
  created_at timestamptz not null default now(),
  check (user_a <> user_b)
);

create table public.invites (
  code text primary key,
  inviter uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'rejected', 'cancelled')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '48 hours'
);

create table public.user_settings (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  -- Off until the user explicitly consents in the app. Nothing is stored while off.
  sharing_enabled boolean not null default false,
  consented_at timestamptz,
  notify_partner_active boolean not null default true,
  -- Monitored apps: [{key, name, emoji, color}]. Reports for keys not listed here are ignored.
  apps jsonb not null default '[
    {"key":"tiktok","name":"TikTok","emoji":"🎵","color":"#111111"},
    {"key":"instagram","name":"Instagram","emoji":"📸","color":"#E1306C"},
    {"key":"youtube","name":"YouTube","emoji":"▶️","color":"#FF0000"},
    {"key":"snapchat","name":"Snapchat","emoji":"👻","color":"#FFFC00"},
    {"key":"whatsapp","name":"WhatsApp","emoji":"💬","color":"#25D366"},
    {"key":"safari","name":"Safari","emoji":"🧭","color":"#0A84FF"},
    {"key":"spotify","name":"Spotify","emoji":"🎧","color":"#1DB954"},
    {"key":"discord","name":"Discord","emoji":"🎮","color":"#5865F2"},
    {"key":"games","name":"Games","emoji":"🕹️","color":"#AF52DE"}
  ]'::jsonb,
  -- sha256 of the device token used by Shortcuts + widget. The plain token never touches the DB.
  ingest_token_hash text unique,
  updated_at timestamptz not null default now()
);

create table public.activity_status (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  state text not null default 'paused' check (state in ('active', 'idle', 'paused')),
  app_key text,
  app_name text,
  app_emoji text,
  app_color text,
  updated_at timestamptz not null default now(),
  last_active_at timestamptz
);

create table public.activity_events (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  app_key text not null,
  app_name text not null,
  app_emoji text,
  event text not null check (event in ('open', 'close')),
  created_at timestamptz not null default now()
);
create index activity_events_user_time on public.activity_events (user_id, created_at desc);

-- ───────────────────────── helpers ─────────────────────────

create function public._partner_of(uid uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select case when c.user_a = uid then c.user_b else c.user_a end
  from public.couples c where c.user_a = uid or c.user_b = uid limit 1
$$;

-- The only partner lookup clients may call: answers for the signed-in user alone.
create function public.my_partner() returns uuid
language sql stable security definer set search_path = '' as $$
  select public._partner_of(auth.uid())
$$;

create function public._user_for_token(p_token text) returns uuid
language sql stable security definer set search_path = '' as $$
  select user_id from public.user_settings
  where p_token is not null and length(p_token) >= 32
    and ingest_token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex')
$$;

create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, left(coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), split_part(new.email, '@', 1), ''), 40));
  insert into public.user_settings (user_id) values (new.id);
  insert into public.activity_status (user_id) values (new.id);
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users for each row execute function public.handle_new_user();

-- ───────────────────────── pairing ─────────────────────────

create function public.create_invite() returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; -- 32 chars, no 0/O/1/I
  v_code text;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if public._partner_of(v_uid) is not null then raise exception 'you are already paired'; end if;
  update public.invites set status = 'cancelled' where inviter = v_uid and status = 'pending';
  loop
    v_code := '';
    for i in 1..6 loop
      v_code := v_code || substr(v_alphabet, 1 + get_byte(extensions.gen_random_bytes(1), 0) % 32, 1);
    end loop;
    exit when not exists (select 1 from public.invites where code = v_code);
  end loop;
  insert into public.invites (code, inviter) values (v_code, v_uid);
  return v_code;
end $$;

create function public.lookup_invite(p_code text)
returns table (inviter_name text, inviter_avatar text)
language sql stable security definer set search_path = '' as $$
  select p.display_name, p.avatar_url
  from public.invites i join public.profiles p on p.id = i.inviter
  where i.code = upper(trim(p_code)) and i.status = 'pending' and i.expires_at > now()
    and i.inviter <> auth.uid()
$$;

create function public.respond_invite(p_code text, p_accept boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.invites;
  v_couple uuid;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  perform pg_advisory_xact_lock(hashtext('together.pairing')); -- serialise all pairing
  select * into v_inv from public.invites
  where code = upper(trim(p_code)) and status = 'pending' and expires_at > now() for update;
  if v_inv.code is null then raise exception 'invite code not found or expired'; end if;
  if v_inv.inviter = v_uid then raise exception 'you cannot accept your own invite'; end if;

  if not p_accept then
    update public.invites set status = 'rejected' where code = v_inv.code;
    return null;
  end if;

  if public._partner_of(v_uid) is not null then raise exception 'you are already paired'; end if;
  if public._partner_of(v_inv.inviter) is not null then raise exception 'this person is already paired'; end if;

  insert into public.couples (user_a, user_b) values (v_inv.inviter, v_uid) returning id into v_couple;
  update public.invites set status = 'accepted' where code = v_inv.code;
  update public.invites set status = 'cancelled' where inviter = v_uid and status = 'pending';
  return v_couple;
end $$;

create function public.disconnect_partner() returns void
language sql security definer set search_path = '' as $$
  delete from public.couples where user_a = auth.uid() or user_b = auth.uid()
$$;

-- ───────────────────────── sharing ─────────────────────────

create function public.set_sharing(p_enabled boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  update public.user_settings
  set sharing_enabled = p_enabled,
      consented_at = case when p_enabled then now() else consented_at end,
      updated_at = now()
  where user_id = v_uid;
  -- Pausing wipes the live status so the partner never sees a frozen "currently using".
  update public.activity_status
  set state = case when p_enabled then 'idle' else 'paused' end,
      app_key = null, app_name = null, app_emoji = null, app_color = null,
      updated_at = now()
  where user_id = v_uid;
end $$;

-- Returns a fresh device token (shown in the app, pasted into the helper Shortcut).
-- Rotating invalidates the previous one.
create function public.rotate_ingest_token() returns text
language plpgsql security definer set search_path = '' as $$
declare v_token text := encode(extensions.gen_random_bytes(24), 'hex'); -- 48 hex chars
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  update public.user_settings
  set ingest_token_hash = encode(extensions.digest(v_token, 'sha256'), 'hex'), updated_at = now()
  where user_id = auth.uid();
  return v_token;
end $$;

-- Called by the iOS Shortcut. p_report is "<app> open", "<app> close" or "close".
-- Returns a short human-readable result so the Shortcut is easy to debug.
create function public.report_activity(p_token text, p_report text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := public._user_for_token(p_token);
  v_settings public.user_settings;
  v_status public.activity_status;
  v_parts text[] := regexp_split_to_array(lower(trim(coalesce(p_report, ''))), '\s+');
  v_key text;
  v_event text;
  v_app jsonb;
begin
  if v_uid is null then raise exception 'invalid device token'; end if;
  select * into v_settings from public.user_settings where user_id = v_uid;
  if not v_settings.sharing_enabled then return 'ignored: sharing is paused'; end if;

  if array_length(v_parts, 1) = 1 and v_parts[1] = 'close' then
    v_event := 'close';
  elsif array_length(v_parts, 1) = 2 and v_parts[2] in ('open', 'close') then
    v_key := v_parts[1];
    v_event := v_parts[2];
  else
    raise exception 'report must look like "tiktok open", "tiktok close" or "close"';
  end if;

  select * into v_status from public.activity_status where user_id = v_uid for update;

  if v_event = 'open' then
    select e.value into v_app from jsonb_array_elements(v_settings.apps) e where e.value ->> 'key' = v_key limit 1;
    if v_app is null then return 'ignored: ' || v_key || ' is not a monitored app'; end if;
    update public.activity_status
    set state = 'active', app_key = v_key, app_name = v_app ->> 'name',
        app_emoji = v_app ->> 'emoji', app_color = v_app ->> 'color',
        updated_at = now(), last_active_at = now()
    where user_id = v_uid;
    insert into public.activity_events (user_id, app_key, app_name, app_emoji, event)
    values (v_uid, v_key, v_app ->> 'name', v_app ->> 'emoji', 'open');
    return 'ok: using ' || (v_app ->> 'name');
  end if;

  if v_status.state <> 'active' then return 'ignored: nothing is open'; end if;
  -- When switching TikTok → Instagram, "tiktok close" can arrive after "instagram open".
  if v_key is not null and v_key <> v_status.app_key then
    return 'ignored: ' || v_key || ' is not the current app';
  end if;
  if v_key is null and v_status.updated_at > now() - interval '5 seconds' then
    return 'ignored: just switched apps';
  end if;

  update public.activity_status
  set state = 'idle', updated_at = now(), last_active_at = now()
  where user_id = v_uid;
  insert into public.activity_events (user_id, app_key, app_name, app_emoji, event)
  values (v_uid, v_status.app_key, v_status.app_name, v_status.app_emoji, 'close');
  return 'ok: closed ' || v_status.app_name;
end $$;

create function public._person_json(uid uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', p.id, 'name', p.display_name, 'avatar_url', p.avatar_url,
    'state', s.state, 'app_name', s.app_name, 'app_emoji', s.app_emoji, 'app_color', s.app_color,
    'updated_at', s.updated_at, 'last_active_at', s.last_active_at)
  from public.profiles p join public.activity_status s on s.user_id = p.id
  where p.id = uid
$$;

-- Read model for the Home Screen widget (which has no Supabase session of its own).
create function public.widget_snapshot(p_token text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := public._user_for_token(p_token);
  v_pid uuid;
begin
  if v_uid is null then raise exception 'invalid device token'; end if;
  v_pid := public._partner_of(v_uid);
  return jsonb_build_object(
    'now', now(),
    'together_since', (select together_since from public.couples where user_a = v_uid or user_b = v_uid),
    'me', public._person_json(v_uid),
    'partner', case when v_pid is null then null else public._person_json(v_pid) end);
end $$;

-- ───────────────────────── privileges + RLS ─────────────────────────

-- Supabase grants everything on public to anon/authenticated by default. Start from zero.
revoke all on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

grant select on public.profiles, public.couples, public.invites, public.user_settings,
  public.activity_status, public.activity_events to authenticated;
grant update (display_name, avatar_url) on public.profiles to authenticated;
grant update (together_since) on public.couples to authenticated;
grant update (notify_partner_active, apps) on public.user_settings to authenticated;
grant delete on public.activity_events to authenticated;

grant execute on function public.my_partner(), public.create_invite(), public.lookup_invite(text),
  public.respond_invite(text, boolean), public.disconnect_partner(), public.set_sharing(boolean),
  public.rotate_ingest_token() to authenticated;
grant execute on function public.report_activity(text, text), public.widget_snapshot(text) to anon, authenticated;

alter table public.profiles enable row level security;
alter table public.couples enable row level security;
alter table public.invites enable row level security;
alter table public.user_settings enable row level security;
alter table public.activity_status enable row level security;
alter table public.activity_events enable row level security;

create policy "own or partner profile" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or id = public.my_partner());
create policy "edit own profile" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "my couple" on public.couples for select to authenticated
  using ((select auth.uid()) in (user_a, user_b));
create policy "edit my couple dates" on public.couples for update to authenticated
  using ((select auth.uid()) in (user_a, user_b)) with check ((select auth.uid()) in (user_a, user_b));

create policy "my invites" on public.invites for select to authenticated
  using (inviter = (select auth.uid()));

create policy "my settings" on public.user_settings for select to authenticated
  using (user_id = (select auth.uid()));
create policy "edit my settings" on public.user_settings for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "own or partner status" on public.activity_status for select to authenticated
  using (user_id = (select auth.uid()) or user_id = public.my_partner());

create policy "own or partner history" on public.activity_events for select to authenticated
  using (user_id = (select auth.uid()) or user_id = public.my_partner());
create policy "delete own history" on public.activity_events for delete to authenticated
  using (user_id = (select auth.uid()));

-- ───────────────────────── realtime + storage ─────────────────────────

alter publication supabase_realtime add table public.activity_status, public.profiles, public.couples;

insert into storage.buckets (id, name, public) values ('avatars', 'avatars', true)
on conflict (id) do nothing;

create policy "avatar read own" on storage.objects for select to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatar insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatar update own" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatar delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
