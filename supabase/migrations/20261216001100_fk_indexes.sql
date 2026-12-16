-- CHRISMA CHRIS — covering indexes for foreign keys (Supabase advisor 0001).
-- Speeds up joins/filters on game hot paths and avoids sequential scans on parent deletes (account anonymisation,
-- group housekeeping). Additive only; no data changes.
create index if not exists assignments_giver_idx            on public.assignments (giver_id);
create index if not exists group_invitations_created_by_idx on public.group_invitations (created_by);
create index if not exists groups_organizer_idx             on public.groups (organizer_id);
create index if not exists guesses_group_idx                on public.guesses (group_id);
create index if not exists guesses_guessed_user_idx         on public.guesses (guessed_user_id);
create index if not exists guesses_guesser_idx              on public.guesses (guesser_id);
create index if not exists identity_reveals_group_idx       on public.identity_reveals (group_id);
create index if not exists identity_reveals_receiver_idx    on public.identity_reveals (receiver_id);
create index if not exists join_requests_decided_by_idx     on public.join_requests (decided_by);
create index if not exists join_requests_user_idx           on public.join_requests (user_id);
create index if not exists message_authors_author_idx       on public.message_authors (author_id);
create index if not exists messages_group_idx               on public.messages (group_id);
create index if not exists messages_sender_idx              on public.messages (sender_id);
create index if not exists notifications_group_idx          on public.notifications (group_id);
create index if not exists points_ledger_user_idx           on public.points_ledger (user_id);
create index if not exists reports_resolved_by_idx          on public.reports (resolved_by);
create index if not exists round_members_user_idx           on public.round_members (user_id);
create index if not exists scheduled_jobs_group_idx         on public.scheduled_jobs (group_id);
create index if not exists secret_identities_user_idx       on public.secret_identities (user_id);
create index if not exists task_submissions_submitted_by_idx on public.task_submissions (submitted_by);
create index if not exists tasks_group_idx                  on public.tasks (group_id);
create index if not exists tasks_round_idx                  on public.tasks (round_id);
create index if not exists user_achievements_achievement_idx on public.user_achievements (achievement_id);
create index if not exists user_achievements_user_idx       on public.user_achievements (user_id);
