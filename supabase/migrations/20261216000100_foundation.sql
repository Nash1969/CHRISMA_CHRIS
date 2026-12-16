-- CHRISMA CHRIS · 0100 · Foundation: extensions, engine configuration, time source, profiles.
-- All timestamps are UTC (timestamptz). Organizer timezone is stored per group for display only.

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- Engine configuration (single row). allow_time_override MUST stay false in production;
-- the test suite enables it to run accelerated games without changing game rules.
create table public.engine_config (
  id boolean primary key default true check (id),
  allow_time_override boolean not null default false,
  min_participants int not null default 3 check (min_participants >= 3),
  max_participants int not null default 60 check (max_participants between 3 and 200),
  max_evidence_bytes bigint not null default 20971520,          -- 20 MB, tune to storage quota
  message_max_length int not null default 1000,
  updated_at timestamptz not null default now()
);
insert into public.engine_config default values;

-- Single source of server time for every game decision. Client clocks are never consulted.
create or replace function public.app_now() returns timestamptz
language plpgsql stable set search_path = '' as $$
declare o text;
begin
  if (select allow_time_override from public.engine_config) then
    o := nullif(current_setting('app.now', true), '');
    if o is not null then return o::timestamptz; end if;
  end if;
  return now();
end $$;

-- Cryptographically secure random integer in [0, n).
create or replace function public.secure_random_int(n int) returns int
language plpgsql volatile set search_path = '' as $$
declare b bytea; v bigint;
begin
  if n <= 0 then raise exception 'n must be positive'; end if;
  b := extensions.gen_random_bytes(6);
  v := (get_byte(b,0)::bigint << 40) | (get_byte(b,1)::bigint << 32) | (get_byte(b,2)::bigint << 24) | (get_byte(b,3)::bigint << 16) | (get_byte(b,4)::bigint << 8) | get_byte(b,5)::bigint;
  return (v % n)::int;
end $$;

-- Fisher-Yates shuffle with the secure generator.
create or replace function public.secure_shuffle(items uuid[]) returns uuid[]
language plpgsql volatile set search_path = '' as $$
declare a uuid[] := items; i int; j int; t uuid;
begin
  if a is null then return a; end if;
  for i in reverse coalesce(array_length(a,1),0)..2 loop
    j := public.secure_random_int(i) + 1;
    t := a[i]; a[i] := a[j]; a[j] := t;
  end loop;
  return a;
end $$;

create or replace function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$ begin new.updated_at := now(); return new; end $$;

-- Application error helper: stable machine-readable codes for the client.
create or replace function public.fail(code text, detail text default null) returns void
language plpgsql set search_path = '' as $$
begin raise exception using errcode = 'P0001', message = code, detail = coalesce(detail, code); end $$;

-- Profiles: one per auth user. Email lives only in auth.users and is never exposed to players.
create table public.profiles (
  id uuid primary key references auth.users(id) on delete restrict,   -- never cascade away other players' history (see delete-account)
  display_name text not null check (char_length(btrim(display_name)) between 2 and 40),
  avatar_path text,
  notification_prefs jsonb not null default '{"round":true,"task":true,"message":true,"reveal":true,"reminder":true}'::jsonb,
  reduce_motion boolean not null default false,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger profiles_touch before update on public.profiles for each row execute function public.touch_updated_at();

-- Create the profile automatically when an auth user signs up (display_name from sign-up metadata).
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(nullif(btrim(new.raw_user_meta_data->>'display_name'), ''), 'New player'))
  on conflict (id) do nothing;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

-- Secret-name vocabulary (50 × 50 = 2,500 combinations per game; collisions retried).
create table public.alias_words (
  kind text not null check (kind in ('adjective','noun')),
  word text not null check (word ~ '^[A-Z][a-z]+$'),
  primary key (kind, word)
);
insert into public.alias_words (kind, word)
select 'adjective', w from unnest(array['Midnight','Mystic','Frosted','Golden','Silent','Winter','Crimson','Silver','Secret','Emerald','Velvet','Starlit','Hidden','Amber','Ivory','Twilight','Moonlit','Gilded','Northern','Whispering','Snowy','Glimmering','Quiet','Wandering','Shimmering','Distant','Gentle','Radiant','Misty','Copper','Sapphire','Scarlet','Lunar','Polar','Velour','Candlelit','Hushed','Drifting','Glowing','Wintry','Silken','Dusky','Bright','Elder','Merry','Noble','Swift','Clever','Brave','Royal']) w
union all
select 'noun', w from unnest(array['Star','Shadow','Raven','Snowflake','Aurora','Phantom','Holly','Moon','Comet','Owl','Lantern','Fox','Bell','Ember','Pine','Sparrow','Cipher','Wreath','Candle','Frost','Reindeer','Mistletoe','Spruce','Robin','Glacier','Lynx','Falcon','Ivy','Harbor','Meteor','Nebula','Quill','Compass','Locket','Ribbon','Sleigh','Chime','Garland','Orbit','Feather','Heron','Willow','Sprite','Tide','Beacon','Summit','Thistle','Crystal','Echo','Marble']) w;
