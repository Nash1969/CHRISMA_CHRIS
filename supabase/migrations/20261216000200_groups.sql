-- CHRISMA CHRIS · 0200 · Groups, settings, membership, invitations, join requests.

create table public.groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 3 and 60),
  description text check (description is null or char_length(description) <= 280),
  organizer_id uuid not null references public.profiles(id),
  timezone text not null default 'Asia/Kolkata' check (char_length(timezone) between 3 and 64),
  status text not null default 'scheduled' check (status in ('draft','scheduled','active','paused','ended','revealed')),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  reveal_at timestamptz not null,
  paused_at timestamptz,
  results_ready boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at > starts_at),
  check (reveal_at >= ends_at)
);
create trigger groups_touch before update on public.groups for each row execute function public.touch_updated_at();
create index groups_status_idx on public.groups (status, starts_at);

-- 1:1 configuration. Locked fields cannot change after the game starts (enforced in update_group_settings).
create table public.group_settings (
  group_id uuid primary key references public.groups(id) on delete cascade,
  round_hours int not null default 24 check (round_hours between 1 and 168),
  task_limit int check (task_limit is null or task_limit between 1 and 20),
  reveal_policy text not null default 'task_optional' check (reveal_policy in ('task_optional','grand_only')),
  points_task int not null default 10 check (points_task between 0 and 100),
  points_guess int not null default 5 check (points_guess between 0 and 100),
  guess_attempts int not null default 1 check (guess_attempts between 1 and 3),
  guessing_enabled boolean not null default true,
  leaderboard_enabled boolean not null default true,
  requires_approval boolean not null default true,
  -- Decision register defaults (UNAPPROVED - see DECISION_REGISTER.md). Late joining is not supported in v1 (D-02).
  review_after_deadline boolean not null default true,
  final_history_visibility text not null default 'involved' check (final_history_visibility in ('involved','group')),
  achievements_enabled boolean not null default false,
  updated_at timestamptz not null default now()
);
create trigger group_settings_touch before update on public.group_settings for each row execute function public.touch_updated_at();

create table public.group_members (
  group_id uuid not null references public.groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'participant' check (role in ('organizer','participant')),
  status text not null default 'active' check (status in ('active','removed','left')),
  joined_at timestamptz not null default now(),
  left_at timestamptz,
  primary key (group_id, user_id)
);
create index group_members_user_idx on public.group_members (user_id) where status = 'active';
create unique index one_organizer_per_group on public.group_members (group_id) where role = 'organizer';

create table public.group_invitations (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  code text not null unique check (code ~ '^[A-Z0-9]{4}-[0-9]{4}$'),
  created_by uuid not null references public.profiles(id),
  expires_at timestamptz,
  revoked_at timestamptz,
  max_uses int check (max_uses is null or max_uses > 0),
  uses int not null default 0,
  created_at timestamptz not null default now()
);
create index group_invitations_group_idx on public.group_invitations (group_id);

create table public.join_requests (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','approved','declined','cancelled')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  decided_by uuid references public.profiles(id)
);
create unique index join_requests_one_pending on public.join_requests (group_id, user_id) where status = 'pending';

create table public.audit_logs (
  id bigint generated always as identity primary key,
  group_id uuid references public.groups(id) on delete cascade,
  actor_id uuid,
  action text not null,
  details jsonb not null default '{}'::jsonb,   -- never contains hidden identity mappings
  created_at timestamptz not null default now()
);
create index audit_logs_group_idx on public.audit_logs (group_id, created_at desc);

create or replace function public.audit(p_group uuid, p_action text, p_details jsonb default '{}'::jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.audit_logs (group_id, actor_id, action, details) values (p_group, auth.uid(), p_action, coalesce(p_details, '{}'::jsonb));
$$;
