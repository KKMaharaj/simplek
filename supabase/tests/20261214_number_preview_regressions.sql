-- C13 (13 Dec 2026): preview_document_number() shows the number the next
-- save will take, and never uses a number up. Made-up login, rolled back.
-- Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  seen text;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'preview-' || owner_id || '@example.com', now(), now());
  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  -- A new business: 01, and looking twice uses nothing up.
  if public.preview_document_number('invoice', 'pv', '2091-04-01') <> 'PV/2091-92/01'
     or public.preview_document_number('invoice', 'PV', '2091-04-01') <> 'PV/2091-92/01' then
    raise exception 'First preview wrong';
  end if;
  if exists (select 1 from public.business_document_counters where user_id = owner_id) then
    raise exception 'Preview used a number up';
  end if;

  -- The preview is what the next save takes.
  seen := public.next_invoice_number('PV', '2091-04-01', '');
  if seen <> 'PV/2091-92/01' then raise exception 'Allocated %', seen; end if;
  if public.preview_document_number('invoice', 'PV', '2091-04-01') <> 'PV/2091-92/02' then
    raise exception 'Preview after one save wrong';
  end if;

  -- A typed higher number moves the next one on.
  insert into public.invoices (user_id, invoice_number, customer_name, invoice_date)
  values (owner_id, 'PV/2091-92/10', 'Customer', '2091-05-01');
  if public.preview_document_number('invoice', 'PV', '2091-04-01') <> 'PV/2091-92/11' then
    raise exception 'Preview ignores a typed number';
  end if;
  if public.next_invoice_number('PV', '2091-04-01', '') <> 'PV/2091-92/11' then
    raise exception 'Save and preview disagree';
  end if;

  -- Quotations have their own series; a new financial year starts again.
  if public.preview_document_number('quotation', 'QTN', '2091-04-01') <> 'QTN/2091-92/01' then
    raise exception 'Quotation preview wrong';
  end if;
  if public.preview_document_number('invoice', 'PV', '2092-04-01') <> 'PV/2092-93/01' then
    raise exception 'New financial year wrong';
  end if;

  -- Bad input is refused; nobody signed in is refused.
  begin
    perform public.preview_document_number('receipt', 'PV', '2091-04-01');
    raise exception 'A bad kind was accepted';
  exception when raise_exception then
    if sqlerrm <> 'Invalid document type' then raise; end if;
  end;
  perform set_config('request.jwt.claim.sub', '', true);
  begin
    perform public.preview_document_number('invoice', 'PV', '2091-04-01');
    raise exception 'Preview worked without a login';
  exception when sqlstate '28000' then null;
  end;
end;
$$;

-- Signed-in users may call it; anon may not.
select case
  when has_function_privilege('authenticated', 'public.preview_document_number(text, text, date)', 'execute')
   and not has_function_privilege('anon', 'public.preview_document_number(text, text, date)', 'execute')
  then 'number preview regressions reached the end'
  else 'number preview grants wrong'
end as result;
rollback;
