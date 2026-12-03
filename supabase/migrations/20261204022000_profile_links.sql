begin;

create or replace function public.icard_valid_profile_links(p_links jsonb)
returns boolean language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(p_links) = 'array' then
    jsonb_array_length(p_links) <= 8 and not exists (
      select 1 from jsonb_array_elements(p_links) as link(value)
      where jsonb_typeof(link.value) <> 'string'
        or char_length(link.value #>> '{}') > 200
        or (link.value #>> '{}') !~ '^https://[^/?#@[:space:]]+([/?#][^[:space:]]*)?$'
    )
  else false end;
$$;

alter table public.icard_cards
  drop constraint if exists icard_profile_links_valid,
  add constraint icard_profile_links_valid check (
    not card_design ? 'links' or public.icard_valid_profile_links(card_design->'links')
  );

create or replace function public.icard_public_card_v2(p_card_id uuid)
returns table (name text, title text, company text, phone text, website text, zalo text, design jsonb)
language sql stable security definer set search_path = '' as $$
  select c.name, c.title, c.company,
    case when c.public_phone then nullif(c.phone, '') end,
    nullif(c.website, ''),
    case when c.public_zalo and c.public_phone then public.icard_zalo_url(c.phone) end,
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
          'industry', c.card_design->'industry',
          'specialty', c.card_design->'specialty',
          'email', c.card_design->'email',
          'whatsapp', c.card_design->'whatsapp',
          'location', c.card_design->'location',
          'address', c.card_design->'address',
          'bio', c.card_design->'bio',
          'social', c.card_design->'social',
          'links', c.card_design->'links'
        )
      else '{}'::jsonb end
    )
  from public.icard_cards as c
  where c.id = p_card_id and c.published;
$$;

commit;
