-- Owner's answer of 14 Dec 2026 (NOTES.md, "Owner's answers"): a business
-- that chose "registered under GST" but hasn't made any invoice yet may turn
-- GST off itself (Settings → Tax and numbering). Once any invoice exists
-- (draft or deleted ones included), turning GST off stays with support
-- (admin_set_gst_registered), as in Part G.
begin;

-- True when the signed-in owner may turn GST off themselves.
create or replace function public.gst_off_allowed()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null
    and exists (select 1 from public.business_profiles p
                where p.user_id = auth.uid() and p.gst_registered)
    and not exists (select 1 from public.invoices i where i.user_id = auth.uid());
$$;
revoke all on function public.gst_off_allowed() from public, anon;
grant execute on function public.gst_off_allowed() to authenticated;

-- The owner's own switch back to plain invoices, before the first invoice.
create or replace function public.turn_gst_off()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  me uuid := auth.uid();
  before_row public.business_profiles;
begin
  if me is null then
    raise exception 'Please log in again.' using errcode = '42501';
  end if;
  select * into before_row from public.business_profiles where user_id = me for update;
  if not found or not before_row.gst_registered then
    raise exception 'Your business is not registered under GST.' using errcode = '22000';
  end if;
  if exists (select 1 from public.invoices i where i.user_id = me) then
    raise exception 'You have already made invoices, so GST can only be turned off by support. Email support.simplek@gmail.com.'
      using errcode = '42501', hint = 'GST_OFF_BY_SUPPORT';
  end if;
  perform set_config('simplek.gst_switch_back', 'on', true);
  update public.business_profiles
    set gst_registered = false, gstin = '', gst_switched_at = now()
    where user_id = me;
  perform set_config('simplek.gst_switch_back', '', true);
  insert into public.audit_log (business_id, actor_id, action, entity, entity_id,
      old_values, new_values)
  values (me, me, 'gst_switch', 'business_profile', me,
    jsonb_build_object('gst_registered', true, 'gstin', before_row.gstin,
                       'gst_registration_type', before_row.gst_registration_type,
                       'gst_registered_on', before_row.gst_registered_on),
    jsonb_build_object('gst_registered', false, 'reason', 'Turned off by the owner before the first invoice'));
end;
$$;
revoke all on function public.turn_gst_off() from public, anon;
grant execute on function public.turn_gst_off() to authenticated;

commit;
