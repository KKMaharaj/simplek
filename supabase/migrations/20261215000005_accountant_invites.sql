-- C5 (change request 13 Dec 2026): accountant invite and "My clients".
--
-- a/c. Inviting an accountant makes a link that works once and expires after
--      7 days; Resend makes a new one (the old one stops working). Only a
--      SHA-256 of the token is kept, never the token itself... except that the
--      owner may ask for the current link again (WhatsApp / SMS), so the token
--      is also kept in a column no app role can read, until it is used.
-- d.   Accepting is done by the accountant-invite Edge Function with the
--      service role (accept_accountant_invite).
-- e.   My clients: shared_businesses gains GSTIN, city, invoices this month
--      and the last invoice date.
-- f.   The owner's list (my_accountants): invited / joined / last opened.
-- g.   remove_accountant ends access at once (viewing_business() checks the
--      row) and returns what the removal email needs.
begin;

alter table public.business_access
  add column if not exists accountant_mobile text not null default ''
    check (accountant_mobile ~ '^[0-9]{0,10}$'),
  add column if not exists invite_token text,
  add column if not exists invite_token_hash text,
  add column if not exists invite_expires_at timestamptz,
  add column if not exists invite_sent_at timestamptz,
  add column if not exists invite_used_at timestamptz,
  add column if not exists joined_at timestamptz,
  add column if not exists last_opened_at timestamptz;
create unique index if not exists business_access_invite_token_hash
  on public.business_access (invite_token_hash) where invite_token_hash is not null;

-- Owners and accountants read and add rows through these columns only; the
-- token columns are for the functions below.
revoke select, insert, update on public.business_access from authenticated;
grant select (id, owner_id, accountant_email, accountant_mobile, created_at,
              invite_sent_at, invite_expires_at, joined_at, last_opened_at)
  on public.business_access to authenticated;
grant insert (owner_id, accountant_email, accountant_mobile)
  on public.business_access to authenticated;

-- The owner's accountants, with how far each has got.
create or replace function public.my_accountants()
returns table (id uuid, accountant_email text, accountant_mobile text,
               created_at timestamptz, invite_sent_at timestamptz,
               invite_expires_at timestamptz, joined_at timestamptz,
               last_opened_at timestamptz, has_account boolean)
language sql stable security definer set search_path = public as $$
  select a.id, a.accountant_email, a.accountant_mobile, a.created_at,
         a.invite_sent_at, a.invite_expires_at,
         coalesce(a.joined_at,
                  case when u.id is not null then greatest(a.created_at, u.email_confirmed_at) end),
         a.last_opened_at,
         u.id is not null
  from public.business_access a
  left join auth.users u
    on lower(u.email) = a.accountant_email and u.email_confirmed_at is not null
       and (coalesce((u.raw_user_meta_data ->> 'password_set')::boolean, false)
            or coalesce(u.encrypted_password, '') <> '')
       and not coalesce((u.raw_user_meta_data ->> 'must_change_password')::boolean, false)
  where a.owner_id = auth.uid()
  order by a.created_at;
$$;

-- A link for an invite: the current one, or a new one when p_new (Resend)
-- or when there is none still valid. Owner only.
create or replace function public.accountant_invite_link(p_access_id uuid, p_new boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  row public.business_access;
  token text;
  business text;
  has_account boolean;
begin
  select * into row from public.business_access
  where id = p_access_id and owner_id = auth.uid()
  for update;
  if not found then
    raise exception 'Accountant not found' using errcode = 'P0002';
  end if;
  token := row.invite_token;
  if p_new or token is null or row.invite_used_at is not null
     or row.invite_expires_at is null or row.invite_expires_at <= now() then
    token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
    update public.business_access
      set invite_token = token,
          invite_token_hash = encode(sha256(convert_to(token, 'UTF8')), 'hex'),
          invite_expires_at = now() + interval '7 days',
          invite_used_at = null,
          invite_sent_at = now()
      where id = row.id;
  else
    update public.business_access set invite_sent_at = now() where id = row.id;
  end if;
  select coalesce(nullif(btrim(p.business_name), ''), 'your client')
    into business from public.business_profiles p where p.user_id = row.owner_id;
  select exists (
    select 1 from auth.users u
    where lower(u.email) = row.accountant_email
      and (coalesce((u.raw_user_meta_data ->> 'password_set')::boolean, false)
           or coalesce(u.encrypted_password, '') <> '')
  ) into has_account;
  return jsonb_build_object(
    'token', token,
    'email', row.accountant_email,
    'mobile', row.accountant_mobile,
    'business_name', coalesce(business, 'your client'),
    'has_account', has_account,
    'expires_at', (select invite_expires_at from public.business_access where id = row.id));
end;
$$;

-- Used by the accountant-invite Edge Function (service role) when a link is
-- opened. Works once; says why it can't when it can't.
create or replace function public.accept_accountant_invite(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  row public.business_access;
  business text;
begin
  select * into row from public.business_access
  where invite_token_hash = encode(sha256(convert_to(coalesce(p_token, ''), 'UTF8')), 'hex')
  for update;
  if not found then
    return jsonb_build_object('status', 'unknown');
  end if;
  select coalesce(nullif(btrim(p.business_name), ''), 'your client')
    into business from public.business_profiles p where p.user_id = row.owner_id;
  business := coalesce(business, 'your client');
  if row.invite_used_at is not null then
    return jsonb_build_object('status', 'used', 'business_name', business);
  end if;
  if row.invite_expires_at <= now() then
    return jsonb_build_object('status', 'expired', 'business_name', business);
  end if;
  update public.business_access
    set invite_used_at = now(), invite_token = null,
        joined_at = coalesce(joined_at, now())
    where id = row.id;
  return jsonb_build_object('status', 'ok', 'email', row.accountant_email,
                            'business_name', business);
end;
$$;

-- For the accountant-invite Edge Function: the account with this email, and
-- whether it already has a password (then it just logs in).
create or replace function public.auth_user_for_email(p_email text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', u.id,
    'has_password', coalesce((u.raw_user_meta_data ->> 'password_set')::boolean, false)
                    or coalesce(u.encrypted_password, '') <> '')
  from auth.users u
  where lower(u.email) = lower(btrim(p_email))
  order by u.created_at
  limit 1;
$$;

-- g. Remove: access ends at once. Returns what the removal email needs.
create or replace function public.remove_accountant(p_access_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  row public.business_access;
  business text;
begin
  delete from public.business_access
  where id = p_access_id and owner_id = auth.uid()
  returning * into row;
  if not found then
    raise exception 'Accountant not found' using errcode = 'P0002';
  end if;
  select coalesce(nullif(btrim(p.business_name), ''), 'Your client')
    into business from public.business_profiles p where p.user_id = row.owner_id;
  return jsonb_build_object('email', row.accountant_email,
                            'joined', row.joined_at is not null or exists (
                              select 1 from auth.users u
                              where lower(u.email) = row.accountant_email
                                and u.email_confirmed_at is not null),
                            'business_name', coalesce(business, 'Your client'));
end;
$$;

-- e. My clients.
drop function if exists public.shared_businesses();
create function public.shared_businesses()
returns table (owner_id uuid, business_name text, viewing boolean, support boolean,
               gstin text, city text, invoices_this_month bigint, last_invoice date)
language sql stable security definer set search_path = public as $$
  select s.owner_id, s.business_name, s.viewing, s.support,
         coalesce(p.gstin, ''), coalesce(p.city, ''),
         (select count(*) from public.invoices i
          where i.user_id = s.owner_id and i.deleted_at is null
            and i.status not in ('draft', 'cancelled')
            and date_trunc('month', i.invoice_date) = date_trunc('month', current_date)),
         (select max(i.invoice_date) from public.invoices i
          where i.user_id = s.owner_id and i.deleted_at is null
            and i.status not in ('draft', 'cancelled'))
  from (
    select a.owner_id,
           coalesce(nullif(btrim(p.business_name), ''), 'Business') as business_name,
           a.owner_id = public.viewing_business() as viewing,
           false as support
    from public.business_access a
    left join public.business_profiles p on p.user_id = a.owner_id
    where a.accountant_email = public.current_verified_email()
    union all
    select v.owner_id,
           coalesce(nullif(btrim(p.business_name), ''), 'Business'),
           true,
           true
    from public.business_viewing v
    left join public.business_profiles p on p.user_id = v.owner_id
    where v.user_id = auth.uid()
      and public.is_super_admin()
      and not exists (select 1 from public.business_access a
                      where a.owner_id = v.owner_id
                        and a.accountant_email = public.current_verified_email())
  ) s
  left join public.business_profiles p on p.user_id = s.owner_id
  order by s.business_name;
$$;

-- f. "Last opened": switching to a client's business is recorded.
create or replace function public.set_viewing_business(p_owner_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  support boolean := false;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_owner_id is null or p_owner_id = auth.uid() then
    delete from public.business_viewing where user_id = auth.uid();
    return auth.uid();
  end if;
  if not exists (
    select 1 from public.business_access a
    where a.owner_id = p_owner_id
      and a.accountant_email = public.current_verified_email()
  ) then
    if not public.is_super_admin() then
      raise exception 'You do not have access to this business';
    end if;
    support := true;
  end if;
  insert into public.business_viewing (user_id, owner_id)
    values (auth.uid(), p_owner_id)
    on conflict (user_id) do update set owner_id = excluded.owner_id;
  if support then
    perform public.admin_audit('support_view', p_owner_id, 'business');
  else
    update public.business_access
      set last_opened_at = now(), joined_at = coalesce(joined_at, now())
      where owner_id = p_owner_id
        and accountant_email = public.current_verified_email();
  end if;
  return p_owner_id;
end;
$$;

-- "Download my data" never carries an invite token.
create or replace function public.export_my_data()
returns jsonb language sql stable security definer set search_path = public as $$
  select x.d || jsonb_build_object('accountant_access', coalesce((
           select jsonb_agg(e - 'invite_token' - 'invite_token_hash')
           from jsonb_array_elements(x.d -> 'accountant_access') e), '[]'::jsonb))
  from (select public.export_account_data(auth.uid()) as d) x;
$$;

revoke all on function public.my_accountants() from public, anon;
revoke all on function public.accountant_invite_link(uuid, boolean) from public, anon;
revoke all on function public.accept_accountant_invite(text) from public, anon, authenticated;
revoke all on function public.remove_accountant(uuid) from public, anon;
revoke all on function public.auth_user_for_email(text) from public, anon, authenticated;
grant execute on function public.auth_user_for_email(text) to service_role;
revoke all on function public.shared_businesses() from public, anon;
grant execute on function public.my_accountants() to authenticated;
grant execute on function public.accountant_invite_link(uuid, boolean) to authenticated;
grant execute on function public.accept_accountant_invite(text) to service_role;
grant execute on function public.remove_accountant(uuid) to authenticated;
grant execute on function public.shared_businesses() to authenticated;

commit;
