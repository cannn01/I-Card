begin;

create table if not exists public.icard_network_preferences (
  owner_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  allow_invites boolean not null default true,
  accept_nfc boolean not null default false,
  save_location boolean not null default false
);
create table if not exists public.icard_received_cards (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  url text not null check (length(url) <= 200 and url ~ '^https://'),
  card_id uuid references public.icard_cards(id) on delete set null,
  name text not null,
  title text not null default '',
  method text not null check (method in ('nfc','qr','link')),
  met_at timestamptz not null default now(),
  category text not null default '' check (category in ('','client','partner','friend')),
  note text not null default '' check (char_length(note) <= 400),
  latitude double precision check (latitude between -90 and 90),
  longitude double precision check (longitude between -180 and 180),
  place text not null default '' check (char_length(place) <= 200),
  located_at timestamptz,
  constraint icard_received_location_pair check ((latitude is null) = (longitude is null)),
  unique (owner_id, url)
);
create table if not exists public.icard_encounters (
  id uuid primary key default gen_random_uuid(),
  received_id uuid not null references public.icard_received_cards(id) on delete cascade,
  owner_id uuid not null references auth.users(id) on delete cascade,
  method text not null check (method in ('nfc','qr','link')),
  met_at timestamptz not null default now(),
  latitude double precision check (latitude between -90 and 90),
  longitude double precision check (longitude between -180 and 180),
  place text not null default '' check (char_length(place) <= 200),
  check ((latitude is null) = (longitude is null))
);
create index if not exists icard_encounters_received on public.icard_encounters(received_id,met_at desc);
create table if not exists public.icard_connections (
  id uuid primary key default gen_random_uuid(),
  user_low uuid not null references auth.users(id) on delete cascade,
  user_high uuid not null references auth.users(id) on delete cascade,
  requester uuid not null,
  state text not null default 'pending' check (state in ('pending','accepted')),
  updated_at timestamptz not null default now(),
  constraint icard_pair_order check (user_low < user_high and requester in (user_low,user_high)),
  unique (user_low,user_high)
);
create table if not exists public.icard_blocks (
  owner_id uuid not null references auth.users(id) on delete cascade,
  blocked_user uuid not null references auth.users(id) on delete cascade,
  primary key(owner_id, blocked_user),
  check (owner_id <> blocked_user)
);
create table if not exists public.icard_tap_tokens (
  id uuid primary key default gen_random_uuid(),
  card_id uuid not null references public.icard_cards(id) on delete cascade,
  expires_at timestamptz not null default now() + interval '2 minutes',
  used_by uuid references auth.users(id) on delete set null,
  unique (card_id)
);
create index if not exists icard_connections_high on public.icard_connections(user_high);

alter table public.icard_network_preferences enable row level security;
alter table public.icard_received_cards enable row level security;
alter table public.icard_encounters enable row level security;
alter table public.icard_connections enable row level security;
alter table public.icard_blocks enable row level security;
alter table public.icard_tap_tokens enable row level security;
revoke all on public.icard_network_preferences, public.icard_received_cards, public.icard_connections,
  public.icard_blocks, public.icard_tap_tokens, public.icard_encounters from public, anon, authenticated;
grant select, insert (allow_invites, accept_nfc, save_location),
  update (allow_invites, accept_nfc, save_location)
  on public.icard_network_preferences to authenticated;
grant select, delete, update (category, note, latitude, longitude, place)
  on public.icard_received_cards to authenticated;
drop policy if exists icard_preferences_owner on public.icard_network_preferences;
create policy icard_preferences_owner on public.icard_network_preferences for all to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
drop policy if exists icard_received_owner on public.icard_received_cards;
create policy icard_received_owner on public.icard_received_cards for all to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));

grant select on public.icard_encounters to authenticated;
drop policy if exists icard_encounters_owner on public.icard_encounters;
create policy icard_encounters_owner on public.icard_encounters for select to authenticated
  using (owner_id = (select auth.uid()));
alter table public.icard_received_cards add column if not exists located_at timestamptz;
grant update (located_at) on public.icard_received_cards to authenticated;

create or replace function public.icard_issue_tap(p_card uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare issued uuid;
begin
  if auth.uid() is null or not exists (
    select 1 from public.icard_cards where id = p_card and owner_id = auth.uid() and published
  ) then
    return null;
  end if;
  insert into public.icard_tap_tokens as token (card_id) values (p_card)
    on conflict (card_id) do update set id = excluded.id, expires_at = excluded.expires_at, used_by = null
    returning token.id into issued;
  return issued;
end $$;

create or replace function public.icard_receive_card(
  p_url text, p_method text, p_card uuid default null
)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
declare info record;
declare received uuid;
declare encounter uuid;
begin
  if me is null or p_method not in ('nfc','qr','link') or p_url is null
    or length(p_url) > 200 or p_url !~ '^https://[^[:space:]]+$' then
    raise exception 'invalid_encounter' using errcode = '22023';
  end if;
  select c.id,c.name,c.title into info from public.icard_cards c
    where c.id = p_card and c.published and c.owner_id <> me;
  if p_card is not null and info.id is null then
    raise exception 'card_unavailable' using errcode = '22023';
  end if;
  insert into public.icard_received_cards as r(owner_id,url,card_id,name,title,method)
    values (me,p_url,info.id,coalesce(info.name,''),coalesce(info.title,''),p_method)
    on conflict(owner_id,url) do update set
      card_id = coalesce(excluded.card_id,r.card_id),
      name = coalesce(nullif(excluded.name,''),r.name),
      title = case when excluded.card_id is null then r.title else excluded.title end,
      method = excluded.method, met_at = excluded.met_at
    returning r.id into received;
  insert into public.icard_encounters(received_id,owner_id,method)
    values (received,me,p_method) returning id into encounter;
  return jsonb_build_object('received_id',received,'encounter_id',encounter);
end $$;

create or replace function public.icard_place_encounter(p_encounter uuid,p_lat double precision,
  p_lng double precision,p_place text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare previous public.icard_encounters%rowtype;
declare me uuid := auth.uid();
begin
  if me is null or not coalesce(
    (select save_location from public.icard_network_preferences where owner_id=me),false
  ) then return false; end if;
  update public.icard_encounters set latitude=p_lat,longitude=p_lng,place=p_place
    where id=p_encounter and owner_id=me
    returning * into previous;
  if previous.id is null then return false; end if;
  update public.icard_received_cards set latitude=p_lat,longitude=p_lng,place=p_place,located_at=previous.met_at
    where id=previous.received_id and owner_id=me and (located_at is null or located_at <= previous.met_at);
  return true;
end $$;

-- Lock each pair for invitation, acceptance and blocking, including the absent-row case.
create or replace function public.icard_pair_lock(a uuid, b uuid)
returns void language sql set search_path = '' as $$
  select pg_advisory_xact_lock(hashtextextended(least(a,b)::text || greatest(a,b)::text,0));
$$;

create or replace function public.icard_invite(p_card uuid, p_tap uuid default null)
returns text language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
declare other_user uuid;
declare auto_accept boolean := false;
declare old_row public.icard_connections%rowtype;
begin
  select c.owner_id into other_user from public.icard_cards c where c.id = p_card and c.published;
  if me is null or other_user is null or other_user = me then return 'unavailable'; end if;
  perform public.icard_pair_lock(me,other_user);
  if exists (select 1 from public.icard_blocks b where
    (b.owner_id,b.blocked_user) in ((me,other_user),(other_user,me))) then return 'unavailable'; end if;
  if not coalesce((select allow_invites from public.icard_network_preferences where owner_id = other_user),true) then
    return 'unavailable';
  end if;
  select * into old_row from public.icard_connections where user_low=least(me,other_user) and user_high=greatest(me,other_user);
  if old_row.id is not null then
    if old_row.state = 'accepted' then return 'accepted'; end if;
    if old_row.requester = me then return 'pending'; end if;
    update public.icard_connections set state='accepted',updated_at=now() where id=old_row.id;
    return 'accepted';
  end if;
  if p_tap is not null and coalesce((select accept_nfc from public.icard_network_preferences where owner_id=other_user),false) then
    update public.icard_tap_tokens set used_by=me
      where id=p_tap and card_id=p_card and expires_at>now() and used_by is null;
    auto_accept := found;
  end if;
  insert into public.icard_connections(user_low,user_high,requester,state)
    values (least(me,other_user),greatest(me,other_user),me,case when auto_accept then 'accepted' else 'pending' end);
  return case when auto_accept then 'accepted' else 'pending' end;
end $$;

create or replace function public.icard_network()
returns table (id uuid, person_id uuid, card_id uuid, name text, title text, company text, status text, updated_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select c.id,p.other_user,profile.id,profile.name,profile.title,profile.company,
    case when c.state='accepted' then 'accepted'
      when c.requester=auth.uid() then 'outgoing' else 'incoming' end,
    c.updated_at
  from public.icard_connections c
  cross join lateral (select case c.user_low when auth.uid() then c.user_high else c.user_low end as other_user) p
  left join public.icard_cards profile on profile.owner_id=p.other_user and profile.slot=0 and profile.published
  where auth.uid() in (c.user_low,c.user_high)
  order by c.updated_at desc;
$$;

create or replace function public.icard_network_action(p_connection uuid, p_action text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
declare peer uuid;
declare row_data public.icard_connections%rowtype;
begin
  select case when c.user_low=me then c.user_high else c.user_low end into peer
    from public.icard_connections c where c.id=p_connection and me in (c.user_low,c.user_high);
  if peer is null then return false; end if;
  perform public.icard_pair_lock(me,peer);
  select * into row_data from public.icard_connections where id=p_connection;
  if row_data.id is null then return false; end if;
  if p_action='accept' and row_data.state='pending' and row_data.requester<>me then
    update public.icard_connections set state='accepted', updated_at=now() where id=p_connection;
  elsif p_action='block' then
    insert into public.icard_blocks(owner_id,blocked_user) values (me,peer) on conflict do nothing;
    delete from public.icard_connections where id=p_connection;
  elsif p_action='remove' then
    delete from public.icard_connections where id=p_connection;
  else
    return false;
  end if;
  return true;
end $$;

create or replace function public.icard_clear_places(p_received uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.icard_encounters set latitude=null,longitude=null,place=''
    where received_id=p_received and owner_id=auth.uid();
  update public.icard_received_cards set latitude=null,longitude=null,place='',located_at=null
    where id=p_received and owner_id=auth.uid();
end $$;
revoke execute on function public.icard_clear_places(uuid) from public, anon, authenticated;
grant execute on function public.icard_clear_places(uuid) to authenticated;

revoke execute on function public.icard_issue_tap(uuid), public.icard_receive_card(text,text,uuid),
  public.icard_pair_lock(uuid,uuid), public.icard_invite(uuid,uuid), public.icard_network(),
  public.icard_place_encounter(uuid,double precision,double precision,text),
  public.icard_network_action(uuid,text) from public, anon, authenticated;
grant execute on function public.icard_issue_tap(uuid), public.icard_receive_card(text,text,uuid),
  public.icard_invite(uuid,uuid), public.icard_network(), public.icard_network_action(uuid,text),
  public.icard_place_encounter(uuid,double precision,double precision,text)
  to authenticated;

commit;
