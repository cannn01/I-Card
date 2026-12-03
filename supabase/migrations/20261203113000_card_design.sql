begin;

alter table public.icard_cards
  add column if not exists card_design jsonb;

-- Photos are normalized JPEG. Bounds cap both row storage and response size.
alter table public.icard_cards
  drop constraint if exists icard_cards_design_valid,
  add constraint icard_cards_design_valid check (
    card_design is null or (
      jsonb_typeof(card_design) = 'object'
      and octet_length(card_design::text) <= 640000
      and coalesce(card_design->>'layout' in
        ('atelier', 'editorial', 'horizon', 'signal', 'portrait', 'signature'), false)
      and (not card_design ? 'tagline' or
        (jsonb_typeof(card_design->'tagline') = 'string' and char_length(card_design->>'tagline') <= 100))
      and (not card_design ? 'email' or
        (jsonb_typeof(card_design->'email') = 'string' and char_length(card_design->>'email') <= 160))
      and (not card_design ? 'whatsapp' or
        (jsonb_typeof(card_design->'whatsapp') = 'string' and char_length(card_design->>'whatsapp') <= 32))
      and (not card_design ? 'location' or
        (jsonb_typeof(card_design->'location') = 'string' and char_length(card_design->>'location') <= 100))
      and (not card_design ? 'address' or
        (jsonb_typeof(card_design->'address') = 'string' and char_length(card_design->>'address') <= 180))
      and (not card_design ? 'bio' or
        (jsonb_typeof(card_design->'bio') = 'string' and char_length(card_design->>'bio') <= 440))
      and (not card_design ? 'social' or
        (jsonb_typeof(card_design->'social') = 'string' and char_length(card_design->>'social') <= 200))
      and (not card_design ? 'show_qr' or jsonb_typeof(card_design->'show_qr') = 'boolean')
      and (not card_design ? 'public_design' or jsonb_typeof(card_design->'public_design') = 'boolean')
      and (not card_design ? 'public_details' or jsonb_typeof(card_design->'public_details') = 'boolean')
      and (not card_design ? 'portrait' or (
        jsonb_typeof(card_design->'portrait') = 'string'
        and char_length(card_design->>'portrait') <= 107000
        and card_design->>'portrait' ~ '^/9j/[A-Za-z0-9+/]*={0,2}$'
      ))
      and (not card_design ? 'profile_background' or coalesce(
        card_design->>'profile_background' in ('indigo','forest','sunset'), false))
      and (not card_design ? 'profile_focal' or (
        jsonb_typeof(card_design->'profile_focal') = 'number'
        and (card_design->>'profile_focal')::numeric between -1 and 1
      ))
      and (not card_design ? 'profile_cover' or (
        jsonb_typeof(card_design->'profile_cover') = 'string'
        and char_length(card_design->>'profile_cover') <= 254000
        and card_design->>'profile_cover' ~ '^/9j/[A-Za-z0-9+/]*={0,2}$'
      ))
      and (not card_design ? 'cover' or (
        jsonb_typeof(card_design->'cover') = 'string'
        and char_length(card_design->>'cover') <= 254000
        and card_design->>'cover' ~ '^/9j/[A-Za-z0-9+/]*={0,2}$'
      ))
    )
  );

grant insert (card_design), update (card_design)
  on table public.icard_cards to authenticated;

-- Reuse the owner RLS policy for writes. Guests only see these approved keys.
create or replace function public.icard_public_card_v2(p_card_id uuid)
returns table (name text, title text, company text, phone text, website text, zalo text, design jsonb)
language sql stable security definer set search_path = '' as $$
  select c.name, c.title, c.company,
    case when c.public_phone then nullif(c.phone, '') end,
    nullif(c.website, ''),
    case when c.public_zalo then nullif(c.zalo, '') end,
    jsonb_strip_nulls(
      case when c.card_design->'public_design' = 'true'::jsonb then
        jsonb_build_object(
          'layout', c.card_design->'layout',
          'portrait', c.card_design->'portrait',
          'profile_cover', c.card_design->'profile_cover',
          'profile_background', c.card_design->'profile_background',
          'profile_focal', c.card_design->'profile_focal',
          'cover', case when c.card_design->>'layout' in ('horizon', 'portrait')
            then c.card_design->'cover' end
        )
      else '{}'::jsonb end
      ||
      case when c.card_design->'public_details' = 'true'::jsonb then
        jsonb_build_object(
          'tagline', c.card_design->'tagline',
          'email', c.card_design->'email',
          'whatsapp', c.card_design->'whatsapp',
          'location', c.card_design->'location',
          'address', c.card_design->'address',
          'bio', c.card_design->'bio',
          'social', c.card_design->'social'
        )
      else '{}'::jsonb end
    )
  from public.icard_cards as c
  where c.id = p_card_id and c.published;
$$;

revoke execute on function public.icard_public_card_v2(uuid) from public, anon, authenticated;
grant execute on function public.icard_public_card_v2(uuid) to anon, authenticated;

commit;
