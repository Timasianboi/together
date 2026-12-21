-- Partner-assisted password reset (no email needed): a signed-in user creates a one-time code for
-- their paired partner; the reset-password Edge Function (service role) redeems it and sets the
-- partner's new password. Only a sha256 of the code is stored; codes last 15 minutes, are
-- single-use, and are burnt after 5 wrong tries.

create table public.password_resets (
  user_id uuid primary key references public.profiles (id) on delete cascade, -- whose password
  created_by uuid not null references public.profiles (id) on delete cascade,
  code_hash text not null,
  attempts int not null default 0,
  expires_at timestamptz not null
);
alter table public.password_resets enable row level security; -- no policies: API roles see nothing
revoke all on public.password_resets from public, anon, authenticated;

-- Called by the app: returns a fresh code for my partner (replacing any earlier one).
create function public.create_partner_reset_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_partner uuid := public._partner_of(v_uid);
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_code text := '';
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if v_partner is null then raise exception 'you are not paired'; end if;
  for i in 1..8 loop
    v_code := v_code || substr(v_alphabet, 1 + get_byte(extensions.gen_random_bytes(1), 0) % 32, 1);
  end loop;
  insert into public.password_resets (user_id, created_by, code_hash, expires_at)
  values (v_partner, v_uid, encode(extensions.digest(v_code, 'sha256'), 'hex'), now() + interval '15 minutes')
  on conflict (user_id) do update
    set created_by = excluded.created_by, code_hash = excluded.code_hash, attempts = 0, expires_at = excluded.expires_at;
  return v_code;
end $$;

-- Called only by the Edge Function (service role). Returns the user id when email + code match a
-- live code from that user's current partner, consuming it; otherwise null (and counts the try).
create function public._redeem_reset_code(p_email text, p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid;
  v_row public.password_resets;
begin
  select id into v_user from auth.users where lower(email) = lower(trim(p_email)) limit 1;
  if v_user is null then return null; end if;
  select * into v_row from public.password_resets where user_id = v_user for update;
  if v_row is null then return null; end if;
  if v_row.expires_at < now() or v_row.attempts >= 5 or v_row.created_by is distinct from public._partner_of(v_user) then
    delete from public.password_resets where user_id = v_user;
    return null;
  end if;
  if v_row.code_hash <> encode(extensions.digest(upper(trim(p_code)), 'sha256'), 'hex') then
    update public.password_resets set attempts = attempts + 1 where user_id = v_user;
    return null;
  end if;
  delete from public.password_resets where user_id = v_user;
  return v_user;
end $$;

revoke all on function public.create_partner_reset_code(), public._redeem_reset_code(text, text) from public, anon, authenticated;
grant execute on function public.create_partner_reset_code() to authenticated;
grant execute on function public._redeem_reset_code(text, text) to service_role;
