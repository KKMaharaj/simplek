-- Round 2, R8 (20 Dec 2026): the short "Business details" screen asks for
-- the business's WhatsApp number. Empty means "same as the phone".
begin;

alter table public.business_profiles
  add column if not exists whatsapp text not null default '';

alter table public.business_profiles
  drop constraint if exists business_profiles_whatsapp_digits;
alter table public.business_profiles
  add constraint business_profiles_whatsapp_digits
  check (whatsapp = '' or whatsapp ~ '^[0-9]{10}$');

commit;
