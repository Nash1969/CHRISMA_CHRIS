-- CHRISMA CHRIS — what a removed (or departed) participant may still read. Owner decision D-11, 2026-12-16.
--
-- Removal (remove_member / leave_group → detach_member) already voids the person's pairings in every round that is not
-- closed, cancels their open tasks, drops them from the group chat, and every write RPC requires an ACTIVE membership.
-- This migration closes the read side so that a former member keeps only their own history:
--   allowed  : historical leaderboard (get_leaderboard), own points and achievements, the reveal of rounds they played
--              (get_reveal, original visibility policy), their own pair chats / tasks / submissions / evidence from
--              CLOSED rounds, player lists of rounds that had started before they left.
--   denied   : the current round's secret assignment, alias and pair chat; tasks of rounds still running; player lists of
--              rounds that start after they left; the group chat; anything administrative (already require_organizer).
-- Helpers keep their OIDs (create or replace), so every existing policy picks up the new rules.

-- Active member of the group?  (Same as is_group_member, for the caller.)
-- private.rls_member(g) already exists and checks status = 'active'.

-- Round has finished (its pairings are history)?
create or replace function private.rls_round_closed(r uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.rounds rd where rd.id = r and rd.status = 'closed');
$$;

-- Player lists: active members see every round; former members only rounds that had started before they left.
create or replace function private.rls_round_member(r uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.rounds rd join public.group_members m on m.group_id = rd.group_id
                  where rd.id = r and m.user_id = auth.uid()
                    and (m.status = 'active' or (m.left_at is not null and rd.starts_at <= m.left_at)));
$$;

-- Who is behind an assignment: the giver sees their own pairing only while it is valid (a removed person's voided
-- current/future pairings disappear); receiver after an authorized reveal; everyone per the final-history policy.
create or replace function private.rls_assignment_visible(a_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.assignments a join public.groups g on g.id = a.group_id join public.group_settings s on s.group_id = a.group_id
     where a.id = a_id and a.status = 'active' and (
       a.giver_id = auth.uid()
       or (a.receiver_id = auth.uid() and exists (select 1 from public.identity_reveals ir where ir.assignment_id = a.id))
       or (g.status = 'revealed' and (s.final_history_visibility = 'group' or a.receiver_id = auth.uid())
           and exists (select 1 from public.group_members m where m.group_id = a.group_id and m.user_id = auth.uid()))));
$$;

-- Tasks, submissions and evidence: the two parties; a former member only for rounds that are closed.
create or replace function private.rls_task_party(t_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.tasks t join public.assignments a on a.id = t.assignment_id
                  where t.id = t_id and (t.receiver_id = auth.uid() or a.giver_id = auth.uid())
                    and (private.rls_member(t.group_id) or private.rls_round_closed(t.round_id)));
$$;

-- Conversations and messages: active members of the conversation; a former member only their own pair chats from
-- closed rounds (never the group chat, never the current round).
create or replace function private.rls_conversation_member(c_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.conversation_members cm join public.conversations c on c.id = cm.conversation_id
     where cm.conversation_id = c_id and cm.user_id = auth.uid()
       and (private.rls_member(c.group_id)
            or (c.kind = 'pair' and exists (select 1 from public.assignments a
                                             where a.id = c.assignment_id and a.status = 'active'
                                               and private.rls_round_closed(a.round_id)))));
$$;

-- The tasks policy referenced the receiver column directly; route both paths through rls_task_party.
drop policy if exists tasks_read on public.tasks;
create policy tasks_read on public.tasks for select to authenticated using (private.rls_task_party(id));

revoke execute on function private.rls_round_closed(uuid) from public, anon;
grant execute on function private.rls_round_closed(uuid) to authenticated, service_role;

-- get_round_view also serves former members (so they can open their history). Restrict it to the same rules:
-- a former member may only open CLOSED rounds (default: their latest closed round) and never sees a voided pairing.
do $$
declare
  f oid := 'public.get_round_view(uuid, uuid)'::regprocedure;
  def text := pg_get_functiondef(f);
  n int := 0;
  old_round text := $o$    select * into rd from public.rounds where group_id = p_group and status in ('active','paused') order by round_no limit 1;$o$;
  new_round text := $n$    select * into rd from public.rounds where group_id = p_group and status in ('active','paused')
      and public.is_group_member(p_group, u) order by round_no limit 1;$n$;
  old_pick text := $o$  else
    select * into rd from public.rounds where id = p_round and group_id = p_group;
  end if;$o$;
  new_pick text := $n$  else
    select * into rd from public.rounds where id = p_round and group_id = p_group;
    if not public.is_group_member(p_group, u) and rd.status is distinct from 'closed' then perform public.fail('round_not_available'); end if;
  end if;$n$;
begin
  if position(old_round in def) = 0 or position(old_pick in def) = 0
     or position('where a.round_id = rd.id and a.giver_id = u;' in def) = 0
     or position('where a.round_id = rd.id and a.receiver_id = u;' in def) = 0 then
    raise exception 'get_round_view changed: removed-member patch does not apply';
  end if;
  def := replace(def, old_round, new_round);
  def := replace(def, old_pick, new_pick);
  def := replace(def, 'where a.round_id = rd.id and a.giver_id = u;', 'where a.round_id = rd.id and a.giver_id = u and a.status = ''active'';');
  def := replace(def, 'where a.round_id = rd.id and a.receiver_id = u;', 'where a.round_id = rd.id and a.receiver_id = u and a.status = ''active'';');
  execute def;
end $$;
