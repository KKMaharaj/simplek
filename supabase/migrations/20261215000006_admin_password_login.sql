-- C8 (change request 13 Dec 2026, the owner's decision of 9 Dec 2026): the
-- super admin logs in with email and password only; the two-step code is no
-- longer asked. Kept: the strong password rule (Supabase Auth), every admin
-- action logged, and now:
--   * the admin area asks for the password again, checked here, and locks
--     for 15 minutes after 5 wrong passwords;
--   * each admin login (and each wrong password) is in the audit log;
--   * the app asks the admin-login-alert Edge Function to email the admin.
-- The admin area is open for the session that passed this check (12 hours
-- at most). A session with the old two-step login (aal2) still counts.
-- SECURITY.md describes the reduced protection.
begin;

create table if not exists public.admin_sessions (
  session_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  opened_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '12 hours'
);
create table if not exists public.admin_login_failures (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  failed_at timestamptz not null default now()
);
create index if not exists admin_login_failures_user_idx
  on public.admin_login_failures (user_id, failed_at desc);
alter table public.admin_sessions enable row level security;
alter table public.admin_login_failures enable row level security;
revoke all on table public.admin_sessions from public, anon, authenticated;
revoke all on table public.admin_login_failures from public, anon, authenticated;

alter table public.audit_log drop constraint if exists audit_log_action_check;
alter table public.audit_log add constraint audit_log_action_check check (action in (
  'edit', 'delete', 'restore',
  'plan_change', 'password_reset', 'suspend', 'reactivate', 'setting_change',
  'integration_change', 'support_view', 'note_added', 'deletion_started',
  'data_export', 'list_export', 'plan_saved', 'access_given', 'access_removed',
  'tally_rename', 'tally_export', 'admin_login', 'admin_login_failed'
));

create or replace function public.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_super_admin_member()
     and (coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
          or exists (
            select 1 from public.admin_sessions s
            where s.user_id = auth.uid()
              and s.session_id::text = auth.jwt() ->> 'session_id'
              and s.expires_at > now()));
$$;

-- The admin area's password step. Returns {ok} or {ok: false, left} or
-- {ok: false, locked_minutes}; never raises for a wrong password, so the
-- failure is kept.
create or replace function public.admin_sign_in(p_password text, p_details jsonb default '{}')
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, extensions
as $$
declare
  me uuid := auth.uid();
  session_text text := auth.jwt() ->> 'session_id';
  last_ok timestamptz;
  failures integer;
  latest timestamptz;
  stored text;
begin
  if me is null or not public.is_super_admin_member() or session_text is null then
    raise exception 'Not found' using errcode = '42501';
  end if;
  select max(opened_at) into last_ok from public.admin_sessions where user_id = me;
  -- Wrong passwords since the last good one (within a day). From the 5th,
  -- the area stays locked for 15 minutes after the latest wrong try.
  select count(*), max(failed_at) into failures, latest
  from public.admin_login_failures
  where user_id = me
    and failed_at > greatest(now() - interval '24 hours', coalesce(last_ok, '-infinity'));
  if failures >= 5 and latest > now() - interval '15 minutes' then
    return jsonb_build_object('ok', false, 'locked_minutes',
      greatest(1, ceil(extract(epoch from (latest + interval '15 minutes' - now())) / 60)::int));
  end if;
  select encrypted_password into stored from auth.users where id = me;
  if coalesce(stored, '') = '' or crypt(coalesce(p_password, ''), stored) <> stored then
    insert into public.admin_login_failures (user_id) values (me);
    insert into public.audit_log (business_id, actor_id, action, entity, entity_id, new_values)
    values (me, me, 'admin_login_failed', 'admin', me,
            coalesce(p_details, '{}') - 'password');
    if failures + 1 >= 5 then
      return jsonb_build_object('ok', false, 'locked_minutes', 15);
    end if;
    return jsonb_build_object('ok', false, 'left', 5 - failures - 1);
  end if;
  insert into public.admin_sessions (session_id, user_id)
  values (session_text::uuid, me)
  on conflict (session_id) do update
    set opened_at = now(), expires_at = now() + interval '12 hours', user_id = me;
  insert into public.audit_log (business_id, actor_id, action, entity, entity_id, new_values)
  values (me, me, 'admin_login', 'admin', me, coalesce(p_details, '{}') - 'password');
  return jsonb_build_object('ok', true);
end;
$$;

-- Leaving the admin area (or logging out) closes it for this session.
create or replace function public.admin_sign_out()
returns void
language sql
volatile
security definer
set search_path = public
as $$
  update public.admin_sessions set expires_at = now()
  where user_id = auth.uid() and session_id::text = auth.jwt() ->> 'session_id';
$$;

revoke all on function public.admin_sign_in(text, jsonb) from public, anon;
revoke all on function public.admin_sign_out() from public, anon;
grant execute on function public.admin_sign_in(text, jsonb) to authenticated;
grant execute on function public.admin_sign_out() to authenticated;

commit;
