-- =====================================================================
--  СтройСмена — схема базы данных Supabase
--  Выполнять в SQL Editor проекта Supabase.
-- =====================================================================

-- Расширения
create extension if not exists "uuid-ossp";

-- ---------------------------------------------------------------------
-- Тип роли
-- ---------------------------------------------------------------------
do $$ begin
  create type user_role as enum ('employee', 'engineer', 'manager', 'director');
exception when duplicate_object then null;
end $$;
alter type user_role add value if not exists 'director';

-- ---------------------------------------------------------------------
-- Профили пользователей (привязаны к auth.users)
-- ---------------------------------------------------------------------
create table if not exists profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text not null default '',
  role        user_role not null default 'employee',
  created_at  timestamptz not null default now()
);

-- Автосоздание профиля при регистрации
create or replace function handle_new_user()
returns trigger language plpgsql security definer as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''));
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- ---------------------------------------------------------------------
-- Объекты (стройплощадки)
-- ---------------------------------------------------------------------
create table if not exists sites (
  id          uuid primary key default uuid_generate_v4(),
  name        text not null,
  address     text,
  latitude    double precision,   -- координаты объекта
  longitude   double precision,
  radius_m    integer not null default 200,  -- разрешённый радиус геозоны, м
  created_at  timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Модуль 1: Смены (контроль выхода на смену с фото)
-- ---------------------------------------------------------------------
create type shift_kind as enum ('day', 'night');

create table if not exists shifts (
  id           uuid primary key default uuid_generate_v4(),
  user_id      uuid not null references profiles(id) on delete cascade,
  site_id      uuid references sites(id) on delete set null,
  shift_kind   shift_kind not null default 'day',  -- дневная / ночная
  photo_url    text not null,
  latitude     double precision,
  longitude    double precision,
  distance_m   double precision,   -- расстояние от объекта до точки съёмки, м
  on_site      boolean not null default false,  -- подтверждено геозоной
  comment      text,
  shift_date   date not null default current_date,
  created_at   timestamptz not null default now()
);
create index if not exists shifts_date_kind_idx on shifts(shift_date, shift_kind);
create index if not exists shifts_user_date_idx on shifts(user_id, shift_date);

-- ---------------------------------------------------------------------
-- Модуль 2: Складской учёт
-- ---------------------------------------------------------------------
create type item_category as enum ('material', 'tool');

create table if not exists items (
  id          uuid primary key default uuid_generate_v4(),
  site_id     uuid references sites(id) on delete cascade,
  name        text not null,
  category    item_category not null default 'material',
  unit        text not null default 'шт',
  quantity    numeric not null default 0,
  location    text,               -- «где лежит»: стеллаж, блок, склад
  created_at  timestamptz not null default now()
);
create index if not exists items_site_idx on items(site_id);

create type txn_type as enum ('in', 'out');

create table if not exists stock_transactions (
  id          uuid primary key default uuid_generate_v4(),
  item_id     uuid not null references items(id) on delete cascade,
  user_id     uuid references profiles(id) on delete set null,
  type        txn_type not null,
  quantity    numeric not null check (quantity > 0),
  comment     text,
  created_at  timestamptz not null default now()
);
create index if not exists txn_item_idx on stock_transactions(item_id);

-- ---------------------------------------------------------------------
-- Модуль 3: Отчёты по объекту
-- ---------------------------------------------------------------------
create table if not exists site_reports (
  id           uuid primary key default uuid_generate_v4(),
  site_id      uuid not null references sites(id) on delete cascade,
  author_id    uuid references profiles(id) on delete set null,
  title        text not null,
  body         text not null default '',
  photo_urls   text[] not null default '{}',
  report_date  date not null default current_date,
  created_at   timestamptz not null default now()
);
create index if not exists reports_site_idx on site_reports(site_id, report_date);

-- ---------------------------------------------------------------------
-- Row Level Security (упрощённые политики для пилота)
-- ---------------------------------------------------------------------
alter table profiles            enable row level security;
alter table sites               enable row level security;
alter table shifts              enable row level security;
alter table items               enable row level security;
alter table stock_transactions  enable row level security;
alter table site_reports        enable row level security;

-- Профили: читать все (для списков/отчётов), менять только свой
create policy "profiles_read"  on profiles for select using (true);
create policy "profiles_self"  on profiles for update using (auth.uid() = id);

-- Директор может менять роль любых профилей
create policy "profiles_director_update" on profiles for update to authenticated
  using (exists (select 1 from profiles p where p.id = auth.uid() and p.role = 'director'))
  with check (exists (select 1 from profiles p where p.id = auth.uid() and p.role = 'director'));

-- Удаление отметок: ИТР/директор — любые, сотрудник — только свои
create policy "shifts_delete" on shifts for delete to authenticated
  using (
    user_id = auth.uid()
    or exists (select 1 from profiles p where p.id = auth.uid()
               and p.role in ('engineer', 'director', 'manager'))
  );

-- Объекты, склад, отчёты — доступны всем авторизованным (пилот)
create policy "sites_all"     on sites              for all using (auth.role() = 'authenticated');
create policy "items_all"     on items              for all using (auth.role() = 'authenticated');
create policy "txn_all"       on stock_transactions for all using (auth.role() = 'authenticated');
create policy "reports_all"   on site_reports       for all using (auth.role() = 'authenticated');

-- Смены: все видят (для контроля), создаёт/правит автор
create policy "shifts_read"   on shifts for select using (auth.role() = 'authenticated');
create policy "shifts_insert" on shifts for insert with check (auth.uid() = user_id);

-- Нельзя засчитать смену вне объекта: только on_site = true и известное место
create or replace function enforce_shift_on_site()
returns trigger language plpgsql as $$
begin
  if not new.on_site then
    raise exception 'Отметка вне геозоны объекта не засчитывается';
  end if;
  if new.latitude is null or new.longitude is null then
    raise exception 'Нет геолокации — отметка не засчитывается';
  end if;
  return new;
end;
$$;

drop trigger if exists shifts_require_on_site on shifts;
create trigger shifts_require_on_site
  before insert on shifts
  for each row execute function enforce_shift_on_site();

-- ---------------------------------------------------------------------
-- Storage bucket для фото
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('photos', 'photos', true)
on conflict (id) do nothing;

create policy "photos_read"  on storage.objects for select using (bucket_id = 'photos');
create policy "photos_write" on storage.objects for insert
  with check (bucket_id = 'photos' and auth.role() = 'authenticated');
