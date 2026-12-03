begin;

create table public.icard_cards (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  slot integer not null default 0 check (slot >= 0),
  name text not null check (char_length(trim(name)) between 1 and 100),
  title text not null default '' check (char_length(title) <= 100),
  company text not null default '' check (char_length(company) <= 100),
  phone text not null default '' check (char_length(phone) <= 32),
  website text not null default '' check (
    char_length(website) <= 200 and
    (website = '' or website ~ '^https://[A-Za-z0-9.-]+(:[0-9]+)?([/?#][^[:space:]]*)?$')
  ),
  zalo text not null default '' check (
    char_length(zalo) <= 200 and
    (zalo = '' or zalo ~ '^https://zalo[.]me/[^[:space:]]+$')
  ),
  public_phone boolean not null default false,
  public_zalo boolean not null default false,
  published boolean not null default false,
  revision integer not null default 1,
  created_at timestamptz not null default now(),
  unique (owner_id, slot)
);

alter table public.icard_cards enable row level security;
revoke all on table public.icard_cards from public, anon, authenticated;
grant select, delete on table public.icard_cards to authenticated;
grant insert (name, title, company, phone, website, zalo, public_phone, public_zalo, published),
      update (name, title, company, phone, website, zalo, public_phone, public_zalo, published)
  on table public.icard_cards to authenticated;

create policy icard_cards_owner on public.icard_cards
  for all to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

create function public.icard_bump_card_revision()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.revision := old.revision + 1;
  return new;
end;
$$;

revoke execute on function public.icard_bump_card_revision() from public, anon, authenticated;
create trigger icard_cards_revision before update on public.icard_cards
  for each row execute function public.icard_bump_card_revision();

-- Khách đọc theo mã thẻ và chỉ thấy các trường được công khai.
create function public.icard_public_card(p_card_id uuid)
returns table (name text, title text, company text, phone text, website text, zalo text)
language sql stable security definer set search_path = '' as $$
  select c.name, c.title, c.company,
    case when c.public_phone then nullif(c.phone, '') end,
    nullif(c.website, ''),
    case when c.public_zalo then nullif(c.zalo, '') end
  from public.icard_cards as c
  where c.id = p_card_id and c.published;
$$;

revoke execute on function public.icard_public_card(uuid) from public, anon, authenticated;
grant execute on function public.icard_public_card(uuid) to anon, authenticated;

commit;