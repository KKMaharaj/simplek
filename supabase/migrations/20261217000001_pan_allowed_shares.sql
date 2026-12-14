-- Owner's answer of 14 Dec 2026 (NOTES.md, "Owner's answers"): the two
-- "Malnad Kitchen" accounts sharing one PAN are the owner's own. The super
-- admin can allow a PAN to be shared: it leaves the warning list in Admin,
-- and accounts with that PAN may keep using it (a new account with it too).
-- Only a one-way code of the PAN is stored, as in pan_invoice_usage.
-- Stopping the permission blocks new accounts with that PAN again; the
-- accounts already using it keep working (pan_shared_before).
begin;

create table if not exists public.pan_allowed_shares (
  pan_hash text primary key,
  allowed_by uuid,
  allowed_at timestamptz not null default now(),
  note text not null default ''
);
alter table public.pan_allowed_shares enable row level security;
revoke all on table public.pan_allowed_shares from anon, authenticated;

create or replace function public.pan_share_allowed(p_pan text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(btrim(p_pan), '') <> ''
    and exists (select 1 from public.pan_allowed_shares s
                where s.pan_hash = public.pan_hash(p_pan));
$$;
revoke all on function public.pan_share_allowed(text) from public, anon, authenticated;

-- The PAN rules on every save: as before, and an allowed PAN may be shared.
create or replace function public.business_profile_pan_rules()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.pan := upper(btrim(coalesce(new.pan, '')));
  -- A GST business: the PAN comes from the GSTIN.
  if new.gst_registered and length(btrim(coalesce(new.gstin, ''))) = 15
     and upper(substr(btrim(new.gstin), 3, 10)) ~ '^[A-Z]{5}[0-9]{4}[A-Z]$' then
    new.pan := upper(substr(btrim(new.gstin), 3, 10));
  end if;
  if tg_op = 'UPDATE' and new.pan is distinct from old.pan then
    new.pan_shared_before := false;
  end if;
  if public.pan_share_allowed(new.pan) then
    new.pan_shared_before := true;
    return new;
  end if;
  if new.pan <> ''
     and (tg_op = 'INSERT' or new.pan is distinct from old.pan)
     and exists (select 1 from public.business_profiles o
                 where o.pan = new.pan and o.user_id <> new.user_id) then
    raise exception 'This PAN is already used in a Simplek account. To get back into that account, use Forgot password or contact us at support.simplek@gmail.com. Or enter a different PAN.'
      using errcode = '23505', hint = 'PAN_TAKEN';
  end if;
  return new;
end;
$$;

create or replace function public.pan_available(p_pan text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null
    and (public.pan_share_allowed(p_pan)
         or not exists (select 1 from public.business_profiles o
                        where o.pan = upper(btrim(coalesce(p_pan, '')))
                          and o.pan <> ''
                          and o.user_id <> auth.uid()));
$$;
revoke all on function public.pan_available(text) from public, anon;
grant execute on function public.pan_available(text) to authenticated;

-- Admin: allow (or stop allowing) the PAN of a business to be shared. The
-- admin never sees the whole PAN, so it is named by one of its businesses.
create or replace function public.admin_allow_shared_pan(
  p_business uuid,
  p_allowed boolean,
  p_note text default ''
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  the_pan text;
begin
  perform public.require_super_admin();
  select pan into the_pan from public.business_profiles where user_id = p_business;
  if coalesce(the_pan, '') = '' then
    raise exception 'This business has no PAN.' using errcode = '22000';
  end if;
  if p_allowed then
    insert into public.pan_allowed_shares (pan_hash, allowed_by, note)
    values (public.pan_hash(the_pan), auth.uid(), btrim(coalesce(p_note, '')))
    on conflict (pan_hash) do update
      set allowed_by = excluded.allowed_by, allowed_at = now(), note = excluded.note;
    update public.business_profiles set pan_shared_before = true
      where pan = the_pan and not pan_shared_before;
  else
    delete from public.pan_allowed_shares where pan_hash = public.pan_hash(the_pan);
  end if;
  perform public.admin_audit('setting_change', p_business, 'pan_share',
    null, jsonb_build_object('pan', public.mask_pan(the_pan), 'allowed', p_allowed,
                             'note', btrim(coalesce(p_note, ''))));
end;
$$;
revoke all on function public.admin_allow_shared_pan(uuid, boolean, text) from public, anon;
grant execute on function public.admin_allow_shared_pan(uuid, boolean, text) to authenticated;

-- PANs used by more than one account, each marked allowed or not.
create or replace function public.admin_duplicate_pans()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_super_admin();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'pan', public.mask_pan(d.pan),
      'allowed', public.pan_share_allowed(d.pan),
      'businesses', d.businesses) order by d.pan)
    from (
      select p.pan, jsonb_agg(jsonb_build_object(
          'user_id', p.user_id, 'business_name', p.business_name,
          'email', lower(u.email), 'joined', u.created_at)
          order by u.created_at) as businesses
      from public.business_profiles p
      left join auth.users u on u.id = p.user_id
      where p.pan <> ''
      group by p.pan
      having count(*) > 1
    ) d), '[]'::jsonb);
end;
$$;
revoke all on function public.admin_duplicate_pans() from public, anon;
grant execute on function public.admin_duplicate_pans() to authenticated;

commit;
