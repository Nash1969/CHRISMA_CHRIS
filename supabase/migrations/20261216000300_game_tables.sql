-- CHRISMA CHRIS · 0300 · Game tables.
-- Privacy model: the link giver -> receiver exists ONLY in public.assignments (and secret_identities.user_id).
-- Every table a receiver can read refers to the pair through an opaque assignment_id, never through giver_id.

alter table public.group_settings
  add column round_count int not null default 5 check (round_count between 1 and 49);

create table public.rounds (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  round_no int not null check (round_no >= 1),
  status text not null default 'scheduled' check (status in ('scheduled','active','paused','closed')),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  opened_at timestamptz,
  closed_at timestamptz,
  unique (group_id, round_no),
  check (ends_at > starts_at)
);
create index rounds_due_idx on public.rounds (status, starts_at, ends_at);

-- Snapshot of who plays each round (membership is frozen when the game starts).
create table public.round_members (
  round_id uuid not null references public.rounds(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  active boolean not null default true,
  primary key (round_id, user_id)
);

-- HIDDEN: giver -> receiver. Readable only by the giver, or by the receiver after a reveal.
create table public.assignments (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  round_id uuid not null references public.rounds(id) on delete cascade,
  giver_id uuid not null references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'active' check (status in ('active','void')),
  created_at timestamptz not null default now(),
  check (giver_id <> receiver_id),
  unique (round_id, giver_id),
  unique (round_id, receiver_id)
);
-- No pair may repeat in the same direction within a game.
create unique index assignments_no_repeat on public.assignments (group_id, giver_id, receiver_id);
create index assignments_receiver_idx on public.assignments (receiver_id, round_id);

-- HIDDEN: secret name per giver per round, unique within the game.
create table public.secret_identities (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  round_id uuid not null references public.rounds(id) on delete cascade,
  assignment_id uuid not null unique references public.assignments(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  alias text not null check (char_length(alias) between 3 and 40),
  unique (group_id, alias),
  unique (round_id, user_id)
);

create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  round_id uuid not null references public.rounds(id) on delete cascade,
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 3 and 80),
  instructions text not null check (char_length(btrim(instructions)) between 3 and 600),
  category text not null,
  evidence_type text not null check (evidence_type in ('photo','video','voice','text')),
  recommendation_id text,
  reveals_identity boolean not null default false,
  status text not null default 'sent' check (status in ('sent','accepted','declined','cancelled','submitted','approved','rejected','expired')),
  decline_reason text check (decline_reason is null or char_length(decline_reason) <= 280),
  feedback text check (feedback is null or char_length(feedback) <= 280),
  hidden_at timestamptz,
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  submitted_at timestamptz,
  reviewed_at timestamptz,
  updated_at timestamptz not null default now()
);
create trigger tasks_touch before update on public.tasks for each row execute function public.touch_updated_at();
create index tasks_assignment_idx on public.tasks (assignment_id, status);
create index tasks_receiver_idx on public.tasks (receiver_id, round_id);

create table public.task_submissions (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(id) on delete cascade,
  submitted_by uuid not null references public.profiles(id) on delete cascade,
  attempt_no int not null check (attempt_no between 1 and 5),
  note text check (note is null or char_length(note) <= 1000),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  unique (task_id, attempt_no)
);

create table public.task_evidence (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid not null references public.task_submissions(id) on delete cascade,
  kind text not null check (kind in ('photo','video','voice','text')),
  storage_path text check (storage_path is null or storage_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9._-]{1,120}$'),
  mime_type text,
  bytes bigint check (bytes is null or bytes >= 0),
  created_at timestamptz not null default now()
);
create index task_evidence_submission_idx on public.task_evidence (submission_id);

-- Conversations: 'pair' = anonymous chat for one assignment; 'group' = whole group with real names.
create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  kind text not null check (kind in ('pair','group')),
  assignment_id uuid unique references public.assignments(id) on delete cascade,
  created_at timestamptz not null default now(),
  check ((kind = 'pair') = (assignment_id is not null))
);
create unique index one_group_chat on public.conversations (group_id) where kind = 'group';

create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('chris','child','member')),
  last_read_at timestamptz,
  muted boolean not null default false,
  primary key (conversation_id, user_id)
);
create index conversation_members_user_idx on public.conversation_members (user_id);

-- Pair messages carry sender_role, never sender_id. Group messages carry sender_id.
create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  group_id uuid not null references public.groups(id) on delete cascade,
  sender_role text not null check (sender_role in ('chris','child','member','system')),
  sender_id uuid references public.profiles(id) on delete set null,
  body text not null check (char_length(body) between 1 and 2000),
  client_id uuid,
  hidden_at timestamptz,
  created_at timestamptz not null default now(),
  check (sender_role not in ('chris','child') or sender_id is null),
  unique (conversation_id, client_id)
);
create index messages_conversation_idx on public.messages (conversation_id, created_at);

-- Private author index used only by security-definer functions (rate limits, moderation warnings).
create table public.message_authors (
  message_id uuid primary key references public.messages(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade
);

-- Guesses: is_correct stays NULL until the identity is revealed (delayed correctness).
create table public.guesses (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  round_id uuid not null references public.rounds(id) on delete cascade,
  guesser_id uuid not null references public.profiles(id) on delete cascade,
  guessed_user_id uuid not null references public.profiles(id) on delete cascade,
  attempt_no int not null check (attempt_no between 1 and 3),
  is_correct boolean,
  evaluated_at timestamptz,
  created_at timestamptz not null default now(),
  check (guesser_id <> guessed_user_id),
  unique (round_id, guesser_id, attempt_no)
);
create index guesses_round_guesser_idx on public.guesses (round_id, guesser_id, attempt_no desc);

create table public.identity_reveals (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  assignment_id uuid not null unique references public.assignments(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('task','grand')),
  revealed_at timestamptz not null default now()
);

-- Append-only, idempotent ledger. A source can award a given user only once.
create table public.points_ledger (
  id bigint generated always as identity primary key,
  group_id uuid not null references public.groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  points int not null check (points between -1000 and 1000),
  reason text not null check (reason in ('task_approved','correct_guess','adjustment')),
  source_type text not null check (source_type in ('task','guess','admin')),
  source_id uuid not null,
  created_at timestamptz not null default now(),
  unique (source_type, source_id, user_id)
);
create index points_ledger_group_idx on public.points_ledger (group_id, user_id);
create or replace function public.ledger_append_only() returns trigger
language plpgsql set search_path = '' as $$ begin raise exception 'points_ledger is append-only'; end $$;
create trigger points_ledger_no_update before update or delete on public.points_ledger
  for each row execute function public.ledger_append_only();

create table public.achievement_definitions (
  id text primary key,
  name text not null,
  description text not null,
  icon text not null,
  sort_order int not null default 0
);
insert into public.achievement_definitions (id, name, description, icon, sort_order) values
  ('champion','Christmas Champion','Finish the game in first place','crown',1),
  ('detective','Mystery Detective','Make a correct guess that gets revealed','fingerprint',2),
  ('taskmaster','Task Master','Complete 5 tasks','tasks',3),
  ('creative','Creative Chris','Complete 3 creativity, music or drawing tasks','palette',4),
  ('unstoppable','Unstoppable','Complete a task in 4 rounds in a row','zap',5),
  ('master','Master of Mystery','Keep your identity hidden for the whole game','mask',6);

create table public.user_achievements (
  group_id uuid not null references public.groups(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  achievement_id text not null references public.achievement_definitions(id),
  awarded_at timestamptz not null default now(),
  primary key (group_id, user_id, achievement_id)
);

-- Notification queue. Payloads are generic: never an alias->person mapping, evidence or guess correctness.
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  group_id uuid references public.groups(id) on delete cascade,
  kind text not null check (kind in ('round_started','round_ending','task_received','task_updated','task_reviewed','message','join_request','join_decided','game_paused','game_resumed','game_ended','grand_reveal','identity_revealed','moderation','reminder')),
  title text not null check (char_length(title) <= 80),
  body text not null check (char_length(body) <= 200),
  route text,
  push_status text not null default 'pending' check (push_status in ('pending','sending','sent','failed','skipped')),
  push_attempts int not null default 0,
  dedupe_key text,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id, dedupe_key)
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);
create index notifications_push_idx on public.notifications (push_status, created_at) where push_status in ('pending','failed');

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.groups(id) on delete cascade,
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('message','task','submission')),
  target_id uuid not null,
  reason text not null check (reason in ('unsafe','harassment','inappropriate','spam','other')),
  details text check (details is null or char_length(details) <= 500),
  content_snapshot text,          -- text only; never the hidden author
  status text not null default 'open' check (status in ('open','dismissed','actioned')),
  action text check (action in ('hide_content','warn_author')),
  resolved_by uuid references public.profiles(id),
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  unique (reporter_id, target_type, target_id)
);
create index reports_group_idx on public.reports (group_id, status);

create table public.device_tokens (
  token text primary key check (char_length(token) between 20 and 4096),
  user_id uuid not null references public.profiles(id) on delete cascade,
  platform text not null default 'android' check (platform in ('android','ios','web')),
  app_version text,
  updated_at timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens (user_id);

create table public.scheduled_jobs (
  id bigint generated always as identity primary key,
  job text not null,
  group_id uuid references public.groups(id) on delete cascade,
  ref_id uuid,
  status text not null check (status in ('done','skipped','failed')),
  details jsonb not null default '{}'::jsonb,
  ran_at timestamptz not null default now()
);
create unique index scheduled_jobs_once on public.scheduled_jobs (job, ref_id) where status = 'done' and ref_id is not null;
