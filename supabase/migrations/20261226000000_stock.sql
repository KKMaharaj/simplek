-- Round 2, R21 (20 Dec 2026): simple stock for products, with no purchase
-- accounting.
--
-- * products.track_stock (off by default; the app offers it for goods only)
--   and products.low_stock_at (optional "Low stock alert at").
-- * stock_movements: every change to an item's stock, one row each, never
--   overwritten. Stock is worked out from the rows, never stored as one
--   number that devices overwrite:
--     opening           opening stock, once per item (+)
--     sale              sold on an invoice (−), written here by the server
--     sale_reversal     a sale undone: the invoice deleted, edited or made
--                       a draft (+), written here by the server
--     stock_in          Add stock (+), with the optional purchase record
--     stock_out         Remove stock, not a sale (−), with a reason
--     count_adjustment  Stock count: counted minus expected (±)
--   The owner writes opening, stock_in, stock_out and count_adjustment
--   (offline phones upload them through the same queue, each row with its
--   own id, so two phones never overwrite each other). Sales are booked
--   here when an invoice is saved, from the invoice's own items: an invoice
--   counts when it is not a draft, cancelled or deleted and is dated on or
--   after the item's opening stock date (the app works it out the same
--   way, lib/stock/stock_ledger.dart).
-- * stock_alerts(): tracked items that are low, out of stock or below zero,
--   for Home's Needs attention.
-- * offline_changes('stock_movements') and report_data() include the rows
--   the owner writes (sales are worked out from the invoices).
begin;

alter table public.products
  add column if not exists track_stock boolean not null default false,
  add column if not exists low_stock_at numeric(14, 3)
    check (low_stock_at is null or low_stock_at >= 0);

create table if not exists public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  movement_date date not null,
  kind text not null check (kind in (
    'opening', 'sale', 'sale_reversal', 'stock_in', 'stock_out', 'count_adjustment'
  )),
  -- Signed: + into stock, − out of it.
  quantity numeric(14, 3) not null,
  reason text check (reason is null or reason in (
    'damaged', 'sample', 'promotion', 'own_use', 'lost', 'other', 'count'
  )),
  note text check (note is null or char_length(note) <= 500),
  invoice_id uuid references public.invoices(id) on delete set null,
  -- Stock count: what was counted, and what Simplek expected.
  counted numeric(14, 3),
  expected numeric(14, 3),
  -- Add stock: an optional record of the purchase (no accounting).
  purchase_date date,
  supplier_name text check (supplier_name is null or char_length(supplier_name) <= 200),
  purchase_bill_no text check (purchase_bill_no is null or char_length(purchase_bill_no) <= 100),
  purchase_value numeric(14, 2) check (purchase_value is null or purchase_value >= 0),
  created_by uuid default auth.uid(),
  device text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint stock_movements_sign check (case kind
    when 'opening' then quantity >= 0
    when 'sale' then quantity < 0
    when 'sale_reversal' then quantity > 0
    when 'stock_in' then quantity > 0
    when 'stock_out' then quantity < 0 and reason is not null and reason <> 'count'
    else true
  end),
  constraint stock_movements_sale_invoice check (
    (kind in ('sale', 'sale_reversal')) = (invoice_id is not null)
  )
);

create unique index if not exists stock_movements_one_opening
  on public.stock_movements (product_id) where kind = 'opening';
create index if not exists stock_movements_user_updated_idx
  on public.stock_movements (user_id, updated_at);
create index if not exists stock_movements_product_idx
  on public.stock_movements (product_id, movement_date);
create index if not exists stock_movements_invoice_idx
  on public.stock_movements (invoice_id) where invoice_id is not null;

drop trigger if exists touch_updated_at on public.stock_movements;
create trigger touch_updated_at before update on public.stock_movements
  for each row execute function public.touch_updated_at();

alter table public.stock_movements enable row level security;

drop policy if exists "Read the business being viewed" on public.stock_movements;
create policy "Read the business being viewed" on public.stock_movements
  for select to authenticated
  using (user_id = (select public.viewing_business()));

-- The owner records stock for their own items; sales are the server's.
drop policy if exists "Owners record stock" on public.stock_movements;
create policy "Owners record stock" on public.stock_movements
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and kind in ('opening', 'stock_in', 'stock_out', 'count_adjustment')
    and invoice_id is null
    and exists (
      select 1 from public.products p
      where p.id = product_id and p.user_id = (select auth.uid())
    )
  );

-- Only the opening stock can be changed (Edit item); everything else is
-- corrected with a new row, so nothing is overwritten silently.
drop policy if exists "Owners edit opening stock" on public.stock_movements;
create policy "Owners edit opening stock" on public.stock_movements
  for update to authenticated
  using (user_id = (select auth.uid()) and kind = 'opening')
  with check (user_id = (select auth.uid()) and kind = 'opening' and invoice_id is null);

revoke all on public.stock_movements from anon;
grant select, insert, update on public.stock_movements to authenticated;

-- Books the difference between what an invoice should take out of stock
-- now and what is already booked for it, per item. Safe to run again.
create or replace function public.sync_invoice_stock(p_invoice_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  inv public.invoices%rowtype;
  line record;
begin
  select * into inv from public.invoices where id = p_invoice_id;
  if not found then
    return;
  end if;
  for line in
    with wanted as (
      select it.product_id, sum(it.quantity) as qty
      from public.invoice_items it
      join public.products p on p.id = it.product_id and p.track_stock
      join public.stock_movements o on o.product_id = p.id and o.kind = 'opening'
      where it.invoice_id = inv.id
        and p.user_id = inv.user_id
        and inv.deleted_at is null
        and inv.status not in ('draft', 'cancelled')
        and inv.invoice_date >= o.movement_date
      group by it.product_id
    ),
    booked as (
      select m.product_id, -sum(m.quantity) as qty
      from public.stock_movements m
      where m.invoice_id = inv.id and m.kind in ('sale', 'sale_reversal')
      group by m.product_id
    )
    select coalesce(w.product_id, b.product_id) as product_id,
           coalesce(w.qty, 0) - coalesce(b.qty, 0) as more
    from wanted w
    full join booked b on b.product_id = w.product_id
  loop
    if line.more <> 0 then
      insert into public.stock_movements (
        user_id, product_id, movement_date, kind, quantity, invoice_id, created_by
      ) values (
        inv.user_id, line.product_id, inv.invoice_date,
        case when line.more > 0 then 'sale' else 'sale_reversal' end,
        -line.more, inv.id, auth.uid()
      );
    end if;
  end loop;
end;
$$;
revoke all on function public.sync_invoice_stock(uuid) from public, anon, authenticated;

-- Every invoice with the item, again (opening stock or Track stock changed).
create or replace function public.sync_product_stock(p_product_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  invoice uuid;
begin
  for invoice in
    select distinct it.invoice_id from public.invoice_items it
    where it.product_id = p_product_id
    union
    select distinct m.invoice_id from public.stock_movements m
    where m.product_id = p_product_id and m.invoice_id is not null
  loop
    perform public.sync_invoice_stock(invoice);
  end loop;
end;
$$;
revoke all on function public.sync_product_stock(uuid) from public, anon, authenticated;

create or replace function public.stock_after_invoice_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_table_name = 'invoices' then
    perform public.sync_invoice_stock(coalesce(new.id, old.id));
  else
    perform public.sync_invoice_stock(coalesce(new.invoice_id, old.invoice_id));
    if tg_op = 'UPDATE' and new.invoice_id is distinct from old.invoice_id then
      perform public.sync_invoice_stock(old.invoice_id);
    end if;
  end if;
  return null;
end;
$$;
revoke all on function public.stock_after_invoice_change() from public, anon, authenticated;

create or replace function public.stock_after_opening_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_table_name = 'products' then
    perform public.sync_product_stock(new.id);
  else
    perform public.sync_product_stock(new.product_id);
  end if;
  return null;
end;
$$;
revoke all on function public.stock_after_opening_change() from public, anon, authenticated;

-- At the end of the saving transaction, after every item is in place, so
-- an edit that replaces the items books only the difference.
drop trigger if exists stock_on_invoice_items on public.invoice_items;
create constraint trigger stock_on_invoice_items
  after insert or update or delete on public.invoice_items
  deferrable initially deferred
  for each row execute function public.stock_after_invoice_change();

drop trigger if exists stock_on_invoices on public.invoices;
create constraint trigger stock_on_invoices
  after update of status, deleted_at, invoice_date on public.invoices
  deferrable initially deferred
  for each row execute function public.stock_after_invoice_change();

drop trigger if exists stock_on_opening on public.stock_movements;
create constraint trigger stock_on_opening
  after insert or update on public.stock_movements
  deferrable initially deferred
  for each row when (new.kind = 'opening')
  execute function public.stock_after_opening_change();

drop trigger if exists stock_on_track_stock on public.products;
create constraint trigger stock_on_track_stock
  after update of track_stock on public.products
  deferrable initially deferred
  for each row when (new.track_stock is distinct from old.track_stock)
  execute function public.stock_after_opening_change();

-- Tracked items that need attention, for Home.
create or replace function public.stock_alerts()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with business as (
    select public.viewing_business() as id where auth.uid() is not null
  ),
  balances as (
    select p.id, p.name, p.uqc_code, p.low_stock_at,
           coalesce(sum(m.quantity), 0) as in_stock
    from public.products p
    join business b on p.user_id = b.id
    left join public.stock_movements m on m.product_id = p.id
    where p.track_stock and p.is_active
    group by p.id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', id, 'name', name, 'uqc_code', uqc_code,
      'low_stock_at', low_stock_at, 'in_stock', in_stock)
    order by in_stock, lower(name)), '[]'::jsonb)
  from balances
  where in_stock <= 0 or (low_stock_at is not null and in_stock <= low_stock_at);
$$;
revoke all on function public.stock_alerts() from public, anon;
grant execute on function public.stock_alerts() to authenticated;

-- The phone's copy gets the rows the owner writes.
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
    when 'stock_movements' then
      select coalesce(jsonb_agg(to_jsonb(m) order by m.created_at), '[]') into result
      from public.stock_movements m
      where m.user_id = owner and m.kind not in ('sale', 'sale_reversal')
        and (p_since is null or m.updated_at >= p_since);
    else
      raise exception 'Unknown table %', p_table using errcode = '22000';
  end case;
  return jsonb_build_object('server_time', now(), 'rows', result);
end;
$$;
revoke all on function public.offline_changes(text, timestamptz) from public, anon;
grant execute on function public.offline_changes(text, timestamptz) to authenticated;

create or replace function public.report_data()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with business as (
    select public.viewing_business() as id where auth.uid() is not null
  ),
  own_invoices as (
    select i.* from public.invoices i join business b on i.user_id = b.id
  )
  select jsonb_build_object(
    'invoices', coalesce((
      select jsonb_agg(
        to_jsonb(i) - 'user_id' - 'deleted_by'
        || jsonb_build_object('items', coalesce((
          select jsonb_agg(to_jsonb(it) - 'invoice_id' order by it.created_at, it.id)
          from public.invoice_items it where it.invoice_id = i.id
        ), '[]'::jsonb))
        order by i.invoice_date, i.created_at)
      from own_invoices i
    ), '[]'::jsonb),
    'payments', coalesce((
      select jsonb_agg(to_jsonb(p) - 'client_request_id' order by p.payment_date, p.created_at)
      from public.payments p join own_invoices i on i.id = p.invoice_id
    ), '[]'::jsonb),
    'quotations', coalesce((
      select jsonb_agg(to_jsonb(q) - 'user_id' order by q.quotation_date, q.created_at)
      from public.quotations q join business b on q.user_id = b.id
    ), '[]'::jsonb),
    'customers', coalesce((
      select jsonb_agg(to_jsonb(c) - 'user_id' order by lower(c.name))
      from public.customers c join business b on c.user_id = b.id
    ), '[]'::jsonb),
    'products', coalesce((
      select jsonb_agg(to_jsonb(pr) - 'user_id' order by lower(pr.name))
      from public.products pr join business b on pr.user_id = b.id
    ), '[]'::jsonb),
    'stock_movements', coalesce((
      select jsonb_agg(to_jsonb(m) - 'user_id' order by m.movement_date, m.created_at)
      from public.stock_movements m join business b on m.user_id = b.id
      where m.kind not in ('sale', 'sale_reversal')
    ), '[]'::jsonb)
  );
$$;
revoke all on function public.report_data() from public, anon;
grant execute on function public.report_data() to authenticated;

notify pgrst, 'reload schema';
commit;
