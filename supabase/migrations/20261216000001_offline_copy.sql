-- Part O1 (change request 29 Nov 2026): the Android app keeps a full copy
-- of the business on the phone.
-- * Every row the phone copies has updated_at, set on each change, so the
--   phone downloads only what changed since its last download.
-- * offline_changes(table, since): the caller's own rows of one table
--   changed since a time (all of them when since is null), with the items
--   of invoices and quotations, and deleted invoices so the phone can drop
--   them. Owner only: an accountant's view stays online.
begin;

alter table public.customers add column if not exists updated_at timestamptz not null default now();
alter table public.invoices add column if not exists updated_at timestamptz not null default now();
alter table public.quotations add column if not exists updated_at timestamptz not null default now();
alter table public.payments add column if not exists updated_at timestamptz not null default now();
alter table public.products add column if not exists updated_at timestamptz not null default now();

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

do $$
declare
  t text;
begin
  foreach t in array array['customers', 'products', 'invoices', 'quotations', 'payments'] loop
    execute format('drop trigger if exists touch_updated_at on public.%I', t);
    execute format('create trigger touch_updated_at before update on public.%I
                    for each row execute function public.touch_updated_at()', t);
  end loop;
end;
$$;

create index if not exists customers_user_updated_idx on public.customers (user_id, updated_at);
create index if not exists products_user_updated_idx on public.products (user_id, updated_at);
create index if not exists invoices_user_updated_idx on public.invoices (user_id, updated_at);
create index if not exists quotations_user_updated_idx on public.quotations (user_id, updated_at);
create index if not exists payments_updated_idx on public.payments (updated_at);

create or replace function public.offline_changes(p_table text, p_since timestamptz default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  owner uuid := auth.uid();
  result jsonb;
begin
  if owner is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  case p_table
    when 'customers' then
      select coalesce(jsonb_agg(to_jsonb(c) order by c.created_at), '[]') into result
      from public.customers c
      where c.user_id = owner and (p_since is null or c.updated_at >= p_since);
    when 'products' then
      select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at), '[]') into result
      from public.products p
      where p.user_id = owner and (p_since is null or p.updated_at >= p_since);
    when 'invoices' then
      select coalesce(jsonb_agg(to_jsonb(i) || jsonb_build_object('items', coalesce((
          select jsonb_agg(to_jsonb(it) order by it.created_at, it.id)
          from public.invoice_items it where it.invoice_id = i.id), '[]'::jsonb))
        order by i.invoice_date, i.created_at), '[]') into result
      from public.invoices i
      where i.user_id = owner
        and (case when p_since is null then i.deleted_at is null
                  else i.updated_at >= p_since end);
    when 'quotations' then
      select coalesce(jsonb_agg(to_jsonb(q) || jsonb_build_object('items', coalesce((
          select jsonb_agg(to_jsonb(it) order by it.id)
          from public.quotation_items it where it.quotation_id = q.id), '[]'::jsonb))
        order by q.quotation_date, q.created_at), '[]') into result
      from public.quotations q
      where q.user_id = owner and (p_since is null or q.updated_at >= p_since);
    when 'payments' then
      select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at), '[]') into result
      from public.payments p
      join public.invoices i on i.id = p.invoice_id
      where i.user_id = owner and i.deleted_at is null
        and (p_since is null or p.updated_at >= p_since or i.updated_at >= p_since);
    else
      raise exception 'Unknown table %', p_table using errcode = '22000';
  end case;
  return jsonb_build_object('server_time', now(), 'rows', result);
end;
$$;
revoke all on function public.offline_changes(text, timestamptz) from public, anon;
grant execute on function public.offline_changes(text, timestamptz) to authenticated;

notify pgrst, 'reload schema';
commit;
