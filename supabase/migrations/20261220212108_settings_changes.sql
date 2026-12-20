-- Transparency log: every time someone adds or removes an app from their shared list, their
-- partner can see it. Written only by a trigger; nobody can edit or delete entries via the API
-- (they disappear only with the account, through the cascade).

create table public.settings_changes (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  app_key text not null,
  app_name text not null,
  app_emoji text,
  change text not null check (change in ('added', 'removed')),
  created_at timestamptz not null default now()
);
create index settings_changes_user_time on public.settings_changes (user_id, created_at desc);

create function public._log_app_changes() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.settings_changes (user_id, app_key, app_name, app_emoji, change)
  select new.user_id, n.value ->> 'key', coalesce(n.value ->> 'name', n.value ->> 'key'), n.value ->> 'emoji', 'added'
  from jsonb_array_elements(new.apps) n
  where not exists (select 1 from jsonb_array_elements(old.apps) o where o.value ->> 'key' = n.value ->> 'key');

  insert into public.settings_changes (user_id, app_key, app_name, app_emoji, change)
  select new.user_id, o.value ->> 'key', coalesce(o.value ->> 'name', o.value ->> 'key'), o.value ->> 'emoji', 'removed'
  from jsonb_array_elements(old.apps) o
  where not exists (select 1 from jsonb_array_elements(new.apps) n where n.value ->> 'key' = o.value ->> 'key');
  return new;
end $$;
revoke all on function public._log_app_changes() from public, anon, authenticated;

create trigger log_app_changes
  after update of apps on public.user_settings
  for each row when (old.apps is distinct from new.apps)
  execute function public._log_app_changes();

revoke all on public.settings_changes from public, anon, authenticated;
grant select on public.settings_changes to authenticated;
alter table public.settings_changes enable row level security;
create policy "own or partner changes" on public.settings_changes for select to authenticated
  using (user_id = (select auth.uid()) or user_id = public.my_partner());

alter publication supabase_realtime add table public.settings_changes;
