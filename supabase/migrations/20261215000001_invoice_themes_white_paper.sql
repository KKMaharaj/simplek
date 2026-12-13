-- C9 (change request 13 Dec 2026): ten invoice colour themes on white paper.
-- The theme is kept in each login's user metadata (invoice_theme). The
-- tinted papers (cream-blue, yellow-blue) move to Royal Blue & Sky, as the
-- owner asked; the old white themes move to the new theme with the same
-- main colour. The app maps old names the same way, so a phone that still
-- has an old name saved shows the same theme.
update auth.users
set raw_user_meta_data = jsonb_set(
  raw_user_meta_data,
  '{invoice_theme}',
  to_jsonb(case raw_user_meta_data ->> 'invoice_theme'
    when 'cream-blue' then 'royal-sky'
    when 'yellow-blue' then 'royal-sky'
    when 'white-blue' then 'royal-sky'
    when 'white-green' then 'forest-lime'
    when 'white-red' then 'maroon-gold'
  end)
)
where raw_user_meta_data ->> 'invoice_theme'
  in ('cream-blue', 'yellow-blue', 'white-blue', 'white-green', 'white-red');
