begin;

alter table public.icard_network_preferences
  add column if not exists share_nfc_meetings boolean not null default false;
grant insert (share_nfc_meetings), update (share_nfc_meetings)
  on public.icard_network_preferences to authenticated;

alter table public.icard_received_cards
  add column if not exists hidden_from_map boolean not null default false;
grant update (hidden_from_map) on public.icard_received_cards to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname='supabase_realtime' and not puballtables)
    and not exists (select 1 from pg_publication_tables where pubname='supabase_realtime'
      and schemaname='public' and tablename='icard_received_cards') then
    alter publication supabase_realtime add table public.icard_received_cards;
  end if;
end $$;

alter table public.icard_tap_tokens
  add column if not exists share_url text;

create table if not exists public.icard_nfc_meetings (
  tap_id uuid primary key,
  receiver_encounter uuid references public.icard_encounters(id) on delete set null,
  sender_encounter uuid references public.icard_encounters(id) on delete set null,
  recorded_at timestamptz not null default now(),
  mirrored_at timestamptz
);
create unique index if not exists icard_nfc_meetings_receiver
  on public.icard_nfc_meetings(receiver_encounter);
create index if not exists icard_nfc_meetings_sender
  on public.icard_nfc_meetings(sender_encounter);
alter table public.icard_nfc_meetings enable row level security;
revoke all on public.icard_nfc_meetings from public, anon, authenticated;

create or replace function public.icard_issue_meeting_tap(p_card uuid, p_url text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare token uuid;
begin
  if p_url is null or length(p_url) > 200 or
    p_url !~ ('^https://[a-zA-Z0-9.-]+(:[0-9]{1,5})?/c/' || p_card::text || '$') then
    return null;
  end if;
  token := public.icard_issue_tap(p_card);
  update public.icard_tap_tokens set share_url = p_url where id = token;
  return token;
end $$;

create or replace function public.icard_receive_nfc(
  p_url text, p_card uuid, p_tap uuid
)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
declare sender uuid;
declare own_card public.icard_cards%rowtype;
declare existing public.icard_encounters%rowtype;
declare local_receipt jsonb;
declare reverse_url text;
declare reverse_card uuid;
declare reverse_encounter uuid;
begin
  select owner_id into sender from public.icard_cards where id=p_card and published;
  if me is null or sender is null or sender=me or p_tap is null then
    return public.icard_receive_card(p_url,'nfc',p_card);
  end if;

  perform public.icard_pair_lock(me,sender);
  perform 1 from public.icard_tap_tokens
    where id=p_tap and card_id=p_card and share_url=p_url and expires_at > now()
      and (used_by is null or used_by=me)
    for update;
  if not found then return public.icard_receive_card(p_url,'nfc',p_card); end if;

  select e.* into existing from public.icard_nfc_meetings m
    join public.icard_encounters e on e.id=m.receiver_encounter
    where m.tap_id=p_tap and e.owner_id=me;
  if found then
    return jsonb_build_object('received_id',existing.received_id,'encounter_id',existing.id);
  end if;
  local_receipt := public.icard_receive_card(p_url,'nfc',p_card);

  if exists (select 1 from public.icard_nfc_meetings where tap_id=p_tap)
    or exists (select 1 from public.icard_blocks b where
      (b.owner_id,b.blocked_user) in ((me,sender),(sender,me)))
    or (select count(*) from public.icard_network_preferences
        where owner_id in (me,sender) and share_nfc_meetings) <> 2 then
    return local_receipt;
  end if;

  select * into own_card from public.icard_cards where owner_id=me and slot=0 and published;
  if not found then return local_receipt; end if;

  reverse_url := left(p_url,length(p_url)-36) || own_card.id::text;
  -- Reuse the sender's saved copy when present so notes and map visibility follow the contact.
  select id into reverse_card from public.icard_received_cards
    where owner_id=sender and card_id=own_card.id
    order by (url=reverse_url) desc, met_at desc, id limit 1;
  if reverse_card is null then
    insert into public.icard_received_cards as r(owner_id,url,card_id,name,title,method)
      values (sender,reverse_url,own_card.id,own_card.name,own_card.title,'nfc')
      on conflict(owner_id,url) do update set
        card_id=excluded.card_id,name=excluded.name,title=excluded.title,
        method=excluded.method,met_at=excluded.met_at
      returning id into reverse_card;
  else
    update public.icard_received_cards
      set name=own_card.name,title=own_card.title,method='nfc',met_at=now()
      where id=reverse_card returning id into reverse_card;
    if reverse_card is null then return local_receipt; end if;
  end if;
  insert into public.icard_encounters(received_id,owner_id,method)
    values (reverse_card,sender,'nfc') returning id into reverse_encounter;
  insert into public.icard_nfc_meetings(tap_id,receiver_encounter,sender_encounter)
    values (p_tap,(local_receipt->>'encounter_id')::uuid,reverse_encounter);
  return local_receipt;
end $$;

create or replace function public.icard_apply_meeting_point(
  p_encounter uuid, p_owner uuid, p_lat double precision, p_lng double precision, p_place text
)
returns boolean language plpgsql set search_path = '' as $$
declare trip public.icard_encounters%rowtype;
begin
  update public.icard_encounters e set latitude=p_lat,longitude=p_lng,place=p_place
    where e.id=p_encounter and e.owner_id=p_owner and exists (
      select 1 from public.icard_received_cards r where r.id=e.received_id
        and r.owner_id=p_owner and not r.hidden_from_map
    )
    returning * into trip;
  if not found then return false; end if;
  update public.icard_received_cards set latitude=p_lat,longitude=p_lng,
    place=p_place,located_at=trip.met_at
    where id=trip.received_id and owner_id=p_owner and not hidden_from_map
      and (located_at is null or located_at <= trip.met_at);
  return found;
end $$;

create or replace function public.icard_place_encounter(
  p_encounter uuid, p_lat double precision, p_lng double precision, p_place text
)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
declare own_save boolean;
declare peer uuid;
declare meet public.icard_nfc_meetings%rowtype;
declare share_allowed boolean := false;
declare own_placed boolean;
declare peer_placed boolean := false;
begin
  if me is null or p_lat is null or p_lng is null
    or not (p_lat between -90 and 90 and p_lng between -180 and 180)
    or p_place is null or char_length(p_place) > 200 then return false; end if;

  select save_location into own_save from public.icard_network_preferences where owner_id=me;
  select m.* into meet from public.icard_nfc_meetings m
    join public.icard_encounters e on e.id=m.receiver_encounter and e.owner_id=me
    where m.receiver_encounter=p_encounter and m.recorded_at > now()-interval '2 minutes';
  if found then
    select owner_id into peer from public.icard_encounters where id=meet.sender_encounter;
    if peer is not null then
      perform public.icard_pair_lock(me,peer);
      share_allowed := (select count(*) from public.icard_network_preferences
          where owner_id in (me,peer) and share_nfc_meetings)=2
        and not exists (select 1 from public.icard_blocks b where
          (b.owner_id,b.blocked_user) in ((me,peer),(peer,me)));
    end if;
  end if;

  if not (coalesce(own_save,false) or share_allowed) then return false; end if;
  own_placed := public.icard_apply_meeting_point(p_encounter,me,p_lat,p_lng,p_place);
  if share_allowed then
    update public.icard_nfc_meetings set mirrored_at=now()
      where tap_id=meet.tap_id and mirrored_at is null;
    if found then
      peer_placed := public.icard_apply_meeting_point(meet.sender_encounter,peer,p_lat,p_lng,p_place);
    end if;
  end if;
  return own_placed or peer_placed;
end $$;

create or replace function public.icard_hide_map_contact(p_received uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.icard_clear_places(p_received);
  update public.icard_received_cards set hidden_from_map=true
    where id=p_received and owner_id=auth.uid();
end $$;

revoke execute on function public.icard_issue_meeting_tap(uuid,text),
  public.icard_receive_nfc(text,uuid,uuid), public.icard_hide_map_contact(uuid),
  public.icard_apply_meeting_point(uuid,uuid,double precision,double precision,text)
  from public, anon, authenticated;
grant execute on function public.icard_issue_meeting_tap(uuid,text),
  public.icard_receive_nfc(text,uuid,uuid), public.icard_hide_map_contact(uuid) to authenticated;

alter table public.icard_cards
  drop constraint if exists icard_card_professional_details,
  add constraint icard_card_professional_details check (
    (not card_design ? 'industry' or
      (jsonb_typeof(card_design->'industry') = 'string' and char_length(card_design->>'industry') <= 100))
    and (not card_design ? 'specialty' or
      (jsonb_typeof(card_design->'specialty') = 'string' and char_length(card_design->>'specialty') <= 180))
  );

create or replace function public.icard_zalo_url(p_phone text)
returns text language sql immutable set search_path = '' as $$
  select 'https://zalo.me/0' || substring(
    regexp_replace(trim(p_phone),'[ .()-]','','g') from '^(?:0|[+]84|84)([35789][0-9]{8})$'
  );
$$;
revoke execute on function public.icard_zalo_url(text) from public, anon, authenticated;

create or replace function public.icard_public_card(p_card_id uuid)
returns table (name text, title text, company text, phone text, website text, zalo text)
language sql stable security definer set search_path = '' as $$
  select c.name, c.title, c.company,
    case when c.public_phone then nullif(c.phone, '') end,
    nullif(c.website, ''),
    case when c.public_zalo and c.public_phone then public.icard_zalo_url(c.phone) end
  from public.icard_cards as c
  where c.id = p_card_id and c.published;
$$;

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
          'social', c.card_design->'social'
        )
      else '{}'::jsonb end
    )
  from public.icard_cards as c
  where c.id = p_card_id and c.published;
$$;

commit;
