-- C6 (change request 13 Dec 2026): "Set up later". An account may skip the
-- business set-up and still add customers and items. The 30-day clean-up of
-- sign-ups never completed must not delete such an account: it only removes
-- logins with no business profile and nothing entered at all.
create or replace function public.privacy_cleanup(p_now timestamptz default now())
returns setof uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  stale uuid;
begin
  update public.audit_log
    set old_values = null, actor_id = null, business_id = null
    where subject_deleted_at is not null
      and subject_deleted_at <= p_now - interval '1 year'
      and (old_values is not null or actor_id is not null or business_id is not null);
  for stale in
    select u.id from auth.users u
    where u.created_at <= p_now - interval '30 days'
      and not exists (select 1 from public.business_profiles p where p.user_id = u.id)
      and not exists (select 1 from public.business_access a
                      where a.accountant_email = lower(u.email))
      and not exists (select 1 from public.account_deletions d where d.user_id = u.id)
      -- C6: set up later, but already in use.
      and not exists (select 1 from public.customers c where c.user_id = u.id)
      and not exists (select 1 from public.products pr where pr.user_id = u.id)
      and not exists (select 1 from public.quotations q where q.user_id = u.id)
      and not exists (select 1 from public.invoices i where i.user_id = u.id)
  loop
    delete from public.consents where user_id = stale;
    delete from auth.users where id = stale;
    return next stale;
  end loop;
end;
$$;
