-- CHRISMA CHRIS · 0600 · Row Level Security.
-- Clients get SELECT only (through these policies) plus UPDATE of a few own-profile columns.
-- Every write goes through the RPCs in 0400/0500. Policy helpers take no user argument (auth.uid() inside),
-- so they cannot be used to probe other people's memberships or pairings.

create or replace function public.rls_member(g uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.group_members m where m.group_id = g and m.user_id = auth.uid() and m.status = 'active');
$$;
create or replace function public.rls_any_member(g uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.group_members m where m.group_id = g and m.user_id = auth.uid());
$$;
create or replace function public.rls_organizer(g uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.group_members m where m.group_id = g and m.user_id = auth.uid() and m.status = 'active' and m.role = 'organizer');
$$;
create or replace function public.rls_shares_group(other uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.group_members a join public.group_members b on b.group_id = a.group_id
                  where a.user_id = auth.uid() and b.user_id = other);
$$;
create or replace function public.rls_round_member(r uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.rounds rd join public.group_members m on m.group_id = rd.group_id
                  where rd.id = r and m.user_id = auth.uid());
$$;
-- Can the caller see who the giver of this assignment is?
create or replace function public.rls_assignment_visible(a_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.assignments a join public.groups g on g.id = a.group_id join public.group_settings s on s.group_id = a.group_id
     where a.id = a_id and (
       a.giver_id = auth.uid()
       or (a.receiver_id = auth.uid() and exists (select 1 from public.identity_reveals ir where ir.assignment_id = a.id))
       or (g.status = 'revealed' and a.status = 'active' and (s.final_history_visibility = 'group' or a.receiver_id = auth.uid())
           and exists (select 1 from public.group_members m where m.group_id = a.group_id and m.user_id = auth.uid()))));
$$;
create or replace function public.rls_is_giver(a_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.assignments a where a.id = a_id and a.giver_id = auth.uid());
$$;
create or replace function public.rls_task_party(t_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.tasks t join public.assignments a on a.id = t.assignment_id
                  where t.id = t_id and (t.receiver_id = auth.uid() or a.giver_id = auth.uid()));
$$;
create or replace function public.rls_submission_party(s_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.task_submissions s where s.id = s_id and public.rls_task_party(s.task_id));
$$;
create or replace function public.rls_conversation_member(c_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.conversation_members cm where cm.conversation_id = c_id and cm.user_id = auth.uid());
$$;

do $$
declare t text;
begin
  foreach t in array array['engine_config','alias_words','profiles','groups','group_settings','group_members','group_invitations',
    'join_requests','audit_logs','rounds','round_members','assignments','secret_identities','tasks','task_submissions','task_evidence',
    'conversations','conversation_members','messages','message_authors','guesses','identity_reveals','points_ledger',
    'achievement_definitions','user_achievements','notifications','reports','device_tokens','scheduled_jobs'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('alter table public.%I force row level security', t);
  end loop;
end $$;

create policy profiles_read on public.profiles for select to authenticated
  using (id = (select auth.uid()) or public.rls_shares_group(id));
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy groups_read on public.groups for select to authenticated using (public.rls_any_member(id));
create policy group_settings_read on public.group_settings for select to authenticated using (public.rls_any_member(group_id));
create policy group_members_read on public.group_members for select to authenticated using (public.rls_any_member(group_id));
create policy group_invitations_read on public.group_invitations for select to authenticated using (public.rls_organizer(group_id));
create policy join_requests_read on public.join_requests for select to authenticated
  using (user_id = (select auth.uid()) or public.rls_organizer(group_id));
create policy audit_logs_read on public.audit_logs for select to authenticated using (public.rls_organizer(group_id));

create policy rounds_read on public.rounds for select to authenticated using (public.rls_any_member(group_id));
create policy round_members_read on public.round_members for select to authenticated using (public.rls_round_member(round_id));

create policy assignments_read on public.assignments for select to authenticated using (public.rls_assignment_visible(id));
create policy secret_identities_read on public.secret_identities for select to authenticated using (public.rls_assignment_visible(assignment_id));

create policy tasks_read on public.tasks for select to authenticated
  using (receiver_id = (select auth.uid()) or public.rls_is_giver(assignment_id));
create policy task_submissions_read on public.task_submissions for select to authenticated using (public.rls_task_party(task_id));
create policy task_evidence_read on public.task_evidence for select to authenticated using (public.rls_submission_party(submission_id));

create policy conversations_read on public.conversations for select to authenticated using (public.rls_conversation_member(id));
create policy conversation_members_read on public.conversation_members for select to authenticated using (user_id = (select auth.uid()));
create policy messages_read on public.messages for select to authenticated using (public.rls_conversation_member(conversation_id));

create policy guesses_read on public.guesses for select to authenticated using (guesser_id = (select auth.uid()));
create policy identity_reveals_read on public.identity_reveals for select to authenticated
  using (receiver_id = (select auth.uid()) or public.rls_is_giver(assignment_id));
create policy points_ledger_read on public.points_ledger for select to authenticated using (user_id = (select auth.uid()));

create policy achievement_definitions_read on public.achievement_definitions for select to authenticated using (true);
create policy user_achievements_read on public.user_achievements for select to authenticated using (public.rls_any_member(group_id));

create policy notifications_read on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy reports_read on public.reports for select to authenticated using (reporter_id = (select auth.uid()));
create policy device_tokens_read on public.device_tokens for select to authenticated using (user_id = (select auth.uid()));
-- engine_config, alias_words, message_authors, scheduled_jobs: no client policies (deny all).
