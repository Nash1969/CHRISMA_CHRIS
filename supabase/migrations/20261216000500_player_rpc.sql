-- CHRISMA CHRIS · 0500 · Player RPCs: tasks, evidence, guesses, messaging, moderation, devices, masked reads.

create or replace function public.group_for_play(p_group uuid) returns public.groups
language plpgsql stable security definer set search_path = '' as $$
declare gr public.groups;
begin
  select * into gr from public.groups where id = p_group;
  if not found or not public.is_group_member(p_group) then perform public.fail('not_member'); end if;
  if gr.status = 'paused' then perform public.fail('game_paused'); end if;
  return gr;
end $$;

create or replace function public.current_round(p_group uuid) returns public.rounds
language sql stable security definer set search_path = '' as $$
  select * from public.rounds where group_id = p_group and status in ('active','paused') order by round_no limit 1;
$$;

-- ───────────── tasks ─────────────
create or replace function public.create_task(p_group uuid, p_title text, p_instructions text, p_category text,
                                              p_evidence_type text, p_recommendation_id text default null,
                                              p_reveals_identity boolean default false) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); gr public.groups; rd public.rounds; a record; st record; n int; tid uuid;
begin
  gr := public.group_for_play(p_group);
  if gr.status <> 'active' then perform public.fail('game_not_active'); end if;
  rd := public.current_round(p_group);
  if rd.id is null or rd.status <> 'active' then perform public.fail('round_not_active'); end if;
  select * into a from public.assignments where round_id = rd.id and giver_id = u and status = 'active';
  if not found then perform public.fail('no_child_this_round'); end if;
  if not (p_category = any (public.valid_categories())) then perform public.fail('invalid_category'); end if;
  select * into st from public.group_settings where group_id = p_group;
  select count(*) into n from public.tasks where assignment_id = a.id and status not in ('cancelled','declined');
  if st.task_limit is not null and n >= st.task_limit then perform public.fail('task_limit_reached'); end if;
  if (select count(*) from public.tasks where assignment_id = a.id and created_at > public.app_now() - interval '1 minute') >= 5 then
    perform public.fail('rate_limited');
  end if;
  if p_reveals_identity then
    if st.reveal_policy <> 'task_optional' then perform public.fail('reveal_not_allowed'); end if;
    if exists (select 1 from public.tasks where assignment_id = a.id and reveals_identity and status not in ('cancelled','declined','expired','rejected')) then
      perform public.fail('reveal_task_exists');
    end if;
  end if;
  insert into public.tasks (group_id, round_id, assignment_id, receiver_id, title, instructions, category, evidence_type, recommendation_id, reveals_identity)
  values (p_group, rd.id, a.id, a.receiver_id, btrim(p_title), btrim(p_instructions), p_category, p_evidence_type, p_recommendation_id, coalesce(p_reveals_identity,false))
  returning id into tid;
  perform public.notify(a.receiver_id, p_group, 'task_received', 'New task from your Chris', 'Open it to accept or decline.', '/g/' || p_group || '/tasks/' || tid);
  return tid;
end $$;

create or replace function public.respond_task(p_task uuid, p_accept boolean, p_reason text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); t record; gr public.groups; giver uuid;
begin
  select * into t from public.tasks where id = p_task for update;
  if not found or t.receiver_id <> u then perform public.fail('not_found'); end if;
  gr := public.group_for_play(t.group_id);
  if t.status <> 'sent' then perform public.fail('invalid_state'); end if;
  if (select status from public.rounds where id = t.round_id) <> 'active' then perform public.fail('round_not_active'); end if;
  update public.tasks set status = case when p_accept then 'accepted' else 'declined' end,
         decline_reason = case when p_accept then null else nullif(btrim(p_reason),'') end, responded_at = public.app_now()
   where id = p_task;
  select giver_id into giver from public.assignments where id = t.assignment_id;
  perform public.notify(giver, t.group_id, 'task_updated', case when p_accept then 'Task accepted' else 'Task declined' end,
                        '"' || left(t.title, 60) || '" was ' || case when p_accept then 'accepted.' else 'declined.' end, '/g/' || t.group_id || '/tasks/' || t.id);
end $$;

create or replace function public.cancel_task(p_task uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); t record;
begin
  select t2.* into t from public.tasks t2 join public.assignments a on a.id = t2.assignment_id where t2.id = p_task and a.giver_id = u for update of t2;
  if not found then perform public.fail('not_found'); end if;
  perform public.group_for_play(t.group_id);
  if t.status <> 'sent' then perform public.fail('cancel_after_acceptance'); end if;   -- D-04
  update public.tasks set status = 'cancelled' where id = p_task;
  perform public.notify(t.receiver_id, t.group_id, 'task_updated', 'Task withdrawn', 'Your Chris withdrew a task.', '/g/' || t.group_id || '/tasks/' || t.id);
end $$;

-- Evidence files are uploaded by the receiver to the private 'evidence' bucket at <group_id>/<task_id>/<file>,
-- then referenced here. Storage policies (0700) restrict upload and download to the two people in the pairing.
create or replace function public.submit_task(p_task uuid, p_note text default null, p_evidence jsonb default '[]'::jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); t record; sid uuid; n int; e jsonb; maxb bigint; giver uuid; has_kind boolean := false;
begin
  select * into t from public.tasks where id = p_task for update;
  if not found or t.receiver_id <> u then perform public.fail('not_found'); end if;
  perform public.group_for_play(t.group_id);
  if t.status not in ('accepted','rejected') then perform public.fail('invalid_state'); end if;
  if (select status from public.rounds where id = t.round_id) <> 'active' then perform public.fail('round_not_active'); end if;
  if jsonb_typeof(coalesce(p_evidence,'[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(p_evidence,'[]'::jsonb)) > 5 then
    perform public.fail('invalid_evidence');
  end if;
  select max_evidence_bytes into maxb from public.engine_config;
  for e in select * from jsonb_array_elements(coalesce(p_evidence,'[]'::jsonb)) loop
    if (e->>'path') is null or (e->>'path') not like t.group_id || '/' || t.id || '/%' then perform public.fail('invalid_evidence_path'); end if;
    if coalesce((e->>'bytes')::bigint, 0) > maxb then perform public.fail('evidence_too_large'); end if;
    if (e->>'kind') = t.evidence_type then has_kind := true; end if;
  end loop;
  if t.evidence_type = 'text' and coalesce(char_length(btrim(p_note)),0) < 3 then perform public.fail('evidence_required'); end if;
  if t.evidence_type <> 'text' and not has_kind then perform public.fail('evidence_required'); end if;
  select count(*) + 1 into n from public.task_submissions where task_id = t.id;
  if n > 5 then perform public.fail('too_many_attempts'); end if;
  insert into public.task_submissions (task_id, submitted_by, attempt_no, note) values (t.id, u, n, nullif(btrim(p_note),'')) returning id into sid;
  insert into public.task_evidence (submission_id, kind, storage_path, mime_type, bytes)
  select sid, x->>'kind', x->>'path', x->>'mime', (x->>'bytes')::bigint from jsonb_array_elements(coalesce(p_evidence,'[]'::jsonb)) x;
  update public.tasks set status = 'submitted', submitted_at = public.app_now() where id = t.id;
  select giver_id into giver from public.assignments where id = t.assignment_id;
  perform public.notify(giver, t.group_id, 'task_updated', 'Task submitted', 'Your child submitted "' || left(t.title, 60) || '". Review it now.', '/g/' || t.group_id || '/tasks/' || t.id);
  return sid;
exception when invalid_text_representation or check_violation then
  perform public.fail('invalid_evidence', sqlerrm);
end $$;

create or replace function public.review_task(p_task uuid, p_approve boolean, p_feedback text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); t record; gr public.groups; rd record; st record; sub uuid;
begin
  select t2.* into t from public.tasks t2 join public.assignments a on a.id = t2.assignment_id
   where t2.id = p_task and a.giver_id = u for update of t2;
  if not found then perform public.fail('not_found'); end if;
  gr := public.group_for_play(t.group_id);
  if gr.status not in ('active','ended') then perform public.fail('game_not_active'); end if;
  if t.status <> 'submitted' then perform public.fail('invalid_state'); end if;
  select * into rd from public.rounds where id = t.round_id;
  select * into st from public.group_settings where group_id = t.group_id;
  if rd.status = 'closed' and not st.review_after_deadline then perform public.fail('round_not_active'); end if;
  select id into sub from public.task_submissions where task_id = t.id order by attempt_no desc limit 1;
  update public.task_submissions set status = case when p_approve then 'approved' else 'rejected' end where id = sub;
  update public.tasks set status = case when p_approve then 'approved' else 'rejected' end,
         feedback = nullif(btrim(p_feedback),''), reviewed_at = public.app_now()
   where id = t.id;
  if not p_approve and rd.status = 'closed' then
    update public.tasks set status = 'expired' where id = t.id;   -- cannot resubmit after the deadline
  end if;
  if p_approve then
    insert into public.points_ledger (group_id, user_id, points, reason, source_type, source_id)
    values (t.group_id, t.receiver_id, st.points_task, 'task_approved', 'task', t.id)
    on conflict (source_type, source_id, user_id) do nothing;
    if t.reveals_identity and public.reveal_assignment(t.assignment_id, 'task') then
      perform public.notify(t.receiver_id, t.group_id, 'identity_revealed', 'Your Chris revealed themselves',
                            'Open round ' || rd.round_no || ' to see who it was.', '/g/' || t.group_id || '/rounds/' || rd.id);
    end if;
  end if;
  perform public.notify(t.receiver_id, t.group_id, 'task_reviewed', case when p_approve then 'Task approved' else 'Task needs another try' end,
                        case when p_approve then '+' || st.points_task || ' points for "' || left(t.title, 50) || '"'
                             else 'Your Chris asked you to try "' || left(t.title, 50) || '" again.' end, '/g/' || t.group_id || '/tasks/' || t.id);
end $$;

-- ───────────── guesses ─────────────
create or replace function public.submit_guess(p_round uuid, p_guessed_user uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); rd record; gr public.groups; st record; a record; n int;
begin
  select * into rd from public.rounds where id = p_round;
  if not found then perform public.fail('not_found'); end if;
  gr := public.group_for_play(rd.group_id);
  if gr.status <> 'active' then perform public.fail('game_not_active'); end if;
  if rd.status = 'scheduled' then perform public.fail('round_not_active'); end if;
  select * into st from public.group_settings where group_id = rd.group_id;
  if not st.guessing_enabled then perform public.fail('guessing_disabled'); end if;
  select * into a from public.assignments where round_id = rd.id and receiver_id = u and status = 'active';
  if not found then perform public.fail('no_chris_this_round'); end if;
  if exists (select 1 from public.identity_reveals where assignment_id = a.id) then perform public.fail('already_revealed'); end if;
  if p_guessed_user = u or not exists (select 1 from public.round_members where round_id = rd.id and user_id = p_guessed_user) then
    perform public.fail('invalid_guess');
  end if;
  select count(*) into n from public.guesses where round_id = rd.id and guesser_id = u;
  if n >= st.guess_attempts then perform public.fail('no_guesses_left'); end if;
  insert into public.guesses (group_id, round_id, guesser_id, guessed_user_id, attempt_no)
  values (rd.group_id, rd.id, u, p_guessed_user, n + 1);
  -- correctness is deliberately NOT returned (delayed until the reveal)
  return jsonb_build_object('attempt_no', n + 1, 'attempts_left', st.guess_attempts - n - 1);
end $$;

-- ───────────── messaging ─────────────
create or replace function public.send_message(p_conversation uuid, p_body text, p_client_id uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); c record; cm record; gst text; mid uuid; existing record; maxlen int; other record;
begin
  select * into c from public.conversations where id = p_conversation;
  select * into cm from public.conversation_members where conversation_id = p_conversation and user_id = u;
  if c.id is null or cm.user_id is null then perform public.fail('not_found'); end if;
  if not public.is_group_member(c.group_id, u) then perform public.fail('not_member'); end if;
  select status into gst from public.groups where id = c.group_id;
  if gst = 'revealed' then perform public.fail('chat_closed'); end if;
  if c.kind = 'pair' and (select status from public.assignments where id = c.assignment_id) = 'void' then perform public.fail('chat_closed'); end if;
  if p_client_id is not null then
    select id, created_at into existing from public.messages where conversation_id = p_conversation and client_id = p_client_id;
    if found then return jsonb_build_object('id', existing.id, 'created_at', existing.created_at, 'duplicate', true); end if;
  end if;
  select message_max_length into maxlen from public.engine_config;
  if p_body is null or char_length(btrim(p_body)) = 0 then perform public.fail('empty_message'); end if;
  if char_length(p_body) > maxlen then perform public.fail('message_too_long'); end if;
  if (select count(*) from public.message_authors ma join public.messages m on m.id = ma.message_id
       where ma.author_id = u and m.created_at > public.app_now() - interval '1 minute') >= 20 then
    perform public.fail('rate_limited');
  end if;
  insert into public.messages (conversation_id, group_id, sender_role, sender_id, body, client_id, created_at)
  values (p_conversation, c.group_id, cm.role, case when cm.role = 'member' then u else null end, btrim(p_body), p_client_id, public.app_now())
  returning id into mid;
  insert into public.message_authors (message_id, author_id) values (mid, u);
  update public.conversation_members set last_read_at = public.app_now() where conversation_id = p_conversation and user_id = u;
  for other in select user_id, role, muted from public.conversation_members where conversation_id = p_conversation and user_id <> u loop
    if not other.muted then
      perform public.notify(other.user_id, c.group_id, 'message',
        case cm.role when 'chris' then 'New message from your Chris' when 'child' then 'New message from your child' else 'New group message' end,
        case when c.kind = 'pair' then 'Tap to read it.' else left(btrim(p_body), 120) end,
        '/g/' || c.group_id || '/chats/' || p_conversation, 'msg:' || p_conversation || ':' || floor(extract(epoch from public.app_now()) / 300)::bigint);
    end if;
  end loop;
  return jsonb_build_object('id', mid, 'created_at', public.app_now(), 'duplicate', false);
end $$;

create or replace function public.mark_conversation_read(p_conversation uuid) returns void
language sql security definer set search_path = '' as $$
  update public.conversation_members set last_read_at = public.app_now() where conversation_id = p_conversation and user_id = auth.uid();
$$;

create or replace function public.set_conversation_muted(p_conversation uuid, p_muted boolean) returns void
language sql security definer set search_path = '' as $$
  update public.conversation_members set muted = p_muted where conversation_id = p_conversation and user_id = auth.uid();
$$;

-- ───────────── moderation ─────────────
create or replace function public.report_content(p_target_type text, p_target uuid, p_reason text, p_details text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); g uuid; snap text; rid uuid; org uuid;
begin
  if p_target_type = 'message' then
    select m.group_id, m.body into g, snap from public.messages m
      join public.conversation_members cm on cm.conversation_id = m.conversation_id and cm.user_id = u where m.id = p_target;
  elsif p_target_type = 'task' then
    select t.group_id, t.title || ': ' || t.instructions into g, snap from public.tasks t join public.assignments a on a.id = t.assignment_id
     where t.id = p_target and (t.receiver_id = u or a.giver_id = u);
  elsif p_target_type = 'submission' then
    select t.group_id, coalesce(s.note, '(media evidence)') into g, snap from public.task_submissions s join public.tasks t on t.id = s.task_id
      join public.assignments a on a.id = t.assignment_id where s.id = p_target and (t.receiver_id = u or a.giver_id = u);
  else perform public.fail('invalid_target'); end if;
  if g is null then perform public.fail('not_found'); end if;
  insert into public.reports (group_id, reporter_id, target_type, target_id, reason, details, content_snapshot)
  values (g, u, p_target_type, p_target, p_reason, nullif(btrim(p_details),''), left(snap, 1000))
  on conflict (reporter_id, target_type, target_id) do update set details = excluded.details
  returning id into rid;
  select organizer_id into org from public.groups where id = g;
  perform public.notify(org, g, 'moderation', 'New report', 'Someone reported content in your group. Review it in Admin.', '/g/' || g || '/admin/moderation');
  perform public.audit(g, 'content_reported', jsonb_build_object('report_id', rid, 'target_type', p_target_type, 'reason', p_reason));
  return rid;
exception when check_violation then perform public.fail('invalid_report', sqlerrm);
end $$;

-- The organizer acts without ever learning who wrote anonymous content: warn_author is delivered by the server.
-- hide_content overwrites the stored text (the report keeps a snapshot), so hidden text is never served again.
create or replace function public.moderate_report(p_report uuid, p_action text) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid; r record; author uuid;
begin
  select * into r from public.reports where id = p_report for update;
  if not found then perform public.fail('not_found'); end if;
  u := public.require_organizer(r.group_id);
  if r.status <> 'open' then perform public.fail('already_decided'); end if;
  if p_action not in ('dismiss','hide_content','warn_author') then perform public.fail('invalid_action'); end if;
  if p_action in ('hide_content','warn_author') then
    if r.target_type = 'message' then
      update public.messages set hidden_at = coalesce(hidden_at, public.app_now()), body = 'Message hidden by organizer' where id = r.target_id and p_action = 'hide_content';
      select author_id into author from public.message_authors where message_id = r.target_id;
    elsif r.target_type = 'task' then
      update public.tasks set hidden_at = coalesce(hidden_at, public.app_now()), title = 'Hidden by organizer', instructions = 'Hidden by organizer' where id = r.target_id and p_action = 'hide_content';
      select a.giver_id into author from public.tasks t join public.assignments a on a.id = t.assignment_id where t.id = r.target_id;
    else
      select submitted_by into author from public.task_submissions where id = r.target_id;
    end if;
    if author is not null then
      perform public.notify(author, r.group_id, 'moderation', 'A message from your organizer',
        case when p_action = 'hide_content' then 'Something you posted was hidden after a report. Please keep the game kind and safe.'
             else 'Something you posted was reported. Please keep the game kind and safe.' end);
    end if;
  end if;
  update public.reports set status = case when p_action = 'dismiss' then 'dismissed' else 'actioned' end,
         action = case when p_action = 'dismiss' then null else p_action end, resolved_by = u, resolved_at = public.app_now()
   where id = p_report;
  perform public.audit(r.group_id, 'report_' || p_action, jsonb_build_object('report_id', p_report));
end $$;

create or replace function public.list_reports(p_group uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_organizer(p_group);
  return coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'target_type', r.target_type, 'target_id', r.target_id, 'reason', r.reason,
            'details', r.details, 'content', r.content_snapshot, 'status', r.status, 'action', r.action,
            'reporter', p.display_name, 'created_at', r.created_at) order by r.created_at desc)
     from public.reports r join public.profiles p on p.id = r.reporter_id where r.group_id = p_group), '[]'::jsonb);
end $$;

-- ───────────── devices & notifications ─────────────
create or replace function public.register_device(p_token text, p_platform text default 'android', p_app_version text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user();
begin
  insert into public.device_tokens (token, user_id, platform, app_version, updated_at) values (p_token, u, p_platform, p_app_version, now())
  on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, app_version = excluded.app_version, updated_at = now();
end $$;

create or replace function public.unregister_device(p_token text) returns void
language sql security definer set search_path = '' as $$
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
$$;

create or replace function public.mark_notifications_read(p_ids uuid[] default null) returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.notifications set read_at = public.app_now()
   where user_id = auth.uid() and read_at is null and (p_ids is null or id = any (p_ids));
  get diagnostics n = row_count; return n;
end $$;

-- Account deletion request: anonymise now; the delete-account Edge Function removes the auth user.
create or replace function public.anonymise_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user();
begin
  if exists (select 1 from public.groups where organizer_id = u and status in ('scheduled','active','paused','ended')) then
    perform public.fail('organizer_of_open_group');
  end if;
  update public.profiles set display_name = 'Former player', avatar_path = null, deleted_at = public.app_now(),
         notification_prefs = '{"round":false,"task":false,"message":false,"reveal":false,"reminder":false}'::jsonb where id = u;
  delete from public.device_tokens where user_id = u;
  update public.group_members gm set status = 'left', left_at = public.app_now()
    from public.groups g where g.id = gm.group_id and gm.user_id = u and g.status in ('draft','scheduled');
end $$;

-- ───────────── masked reads ─────────────
create or replace function public.task_json(t public.tasks, viewer_is_giver boolean) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', t.id, 'round_id', t.round_id, 'title', case when t.hidden_at is null then t.title else 'Hidden by organizer' end,
    'instructions', case when t.hidden_at is null then t.instructions else '' end, 'category', t.category, 'evidence_type', t.evidence_type,
    'status', t.status, 'reveals_identity', t.reveals_identity, 'decline_reason', t.decline_reason, 'feedback', t.feedback,
    'created_at', t.created_at, 'submitted_at', t.submitted_at, 'reviewed_at', t.reviewed_at, 'hidden', t.hidden_at is not null,
    'direction', case when viewer_is_giver then 'sent' else 'received' end,
    'submission', (select jsonb_build_object('id', s.id, 'attempt_no', s.attempt_no, 'note', s.note, 'status', s.status, 'created_at', s.created_at,
                     'evidence', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'path', e.storage_path, 'mime', e.mime_type, 'bytes', e.bytes))
                                            from public.task_evidence e where e.submission_id = s.id), '[]'::jsonb))
                   from public.task_submissions s where s.task_id = t.id order by s.attempt_no desc limit 1));
$$;

-- Everything the Home / Round screens need for one round, with hidden fields masked for this viewer.
create or replace function public.get_round_view(p_group uuid, p_round uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.require_user(); gr record; rd record; st record; mine record; theirs record; revealed boolean;
        as_chris jsonb; as_child jsonb; guess record; n_guess int;
begin
  select * into gr from public.groups where id = p_group;
  if not found or not public.is_group_member(p_group, u) and not exists (select 1 from public.group_members where group_id = p_group and user_id = u) then
    perform public.fail('not_member');
  end if;
  select * into st from public.group_settings where group_id = p_group;
  if p_round is null then
    select * into rd from public.rounds where group_id = p_group and status in ('active','paused') order by round_no limit 1;
    if not found then select * into rd from public.rounds where group_id = p_group and status = 'closed' order by round_no desc limit 1; end if;
  else
    select * into rd from public.rounds where id = p_round and group_id = p_group;
  end if;
  if rd.id is not null then
    select a.*, si.alias, cv.id conv into mine from public.assignments a join public.secret_identities si on si.assignment_id = a.id
      left join public.conversations cv on cv.assignment_id = a.id where a.round_id = rd.id and a.giver_id = u;
    if mine.id is not null then
      as_chris := jsonb_build_object('assignment_id', mine.id, 'status', mine.status, 'my_alias', mine.alias, 'conversation_id', mine.conv,
        'child', (select jsonb_build_object('id', p.id, 'display_name', p.display_name, 'avatar_path', p.avatar_path) from public.profiles p where p.id = mine.receiver_id),
        'revealed_to_child', exists (select 1 from public.identity_reveals where assignment_id = mine.id),
        'tasks', coalesce((select jsonb_agg(public.task_json(t, true) order by t.created_at) from public.tasks t where t.assignment_id = mine.id), '[]'::jsonb));
    end if;
    select a.*, si.alias, cv.id conv into theirs from public.assignments a join public.secret_identities si on si.assignment_id = a.id
      left join public.conversations cv on cv.assignment_id = a.id where a.round_id = rd.id and a.receiver_id = u;
    if theirs.id is not null then
      revealed := exists (select 1 from public.identity_reveals where assignment_id = theirs.id);
      select count(*) into n_guess from public.guesses where round_id = rd.id and guesser_id = u;
      select * into guess from public.guesses where round_id = rd.id and guesser_id = u order by attempt_no desc limit 1;
      as_child := jsonb_build_object('status', theirs.status, 'chris_alias', theirs.alias, 'conversation_id', theirs.conv, 'revealed', revealed,
        'chris', case when revealed then (select jsonb_build_object('id', p.id, 'display_name', p.display_name, 'avatar_path', p.avatar_path)
                                          from public.profiles p where p.id = theirs.giver_id) end,
        'guess', jsonb_build_object('attempts_used', n_guess, 'attempts_allowed', st.guess_attempts, 'enabled', st.guessing_enabled,
                   'guessed_user_id', guess.guessed_user_id,
                   'is_correct', case when revealed then guess.is_correct end),
        'tasks', coalesce((select jsonb_agg(public.task_json(t, false) order by t.created_at) from public.tasks t where t.assignment_id = theirs.id), '[]'::jsonb));
    end if;
  end if;
  return jsonb_build_object(
    'group', jsonb_build_object('id', gr.id, 'name', gr.name, 'status', gr.status, 'starts_at', gr.starts_at, 'ends_at', gr.ends_at,
             'reveal_at', gr.reveal_at, 'paused_at', gr.paused_at, 'timezone', gr.timezone, 'is_organizer', gr.organizer_id = u,
             'round_count', (select count(*) from public.rounds where group_id = gr.id)),
    'settings', to_jsonb(st) - 'group_id' - 'updated_at',
    'server_time', public.app_now(),
    'round', case when rd.id is null then null else jsonb_build_object('id', rd.id, 'round_no', rd.round_no, 'status', rd.status, 'starts_at', rd.starts_at, 'ends_at', rd.ends_at) end,
    'as_chris', as_chris, 'as_child', as_child,
    'my_points', (select coalesce(sum(points),0) from public.points_ledger where group_id = p_group and user_id = u));
end $$;

-- Competition ranking (1,2,3,3,5). Only shown when enabled, and always after the reveal.
create or replace function public.get_leaderboard(p_group uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.require_user(); gr record; enabled boolean;
begin
  select * into gr from public.groups where id = p_group;
  if not found or not exists (select 1 from public.group_members where group_id = p_group and user_id = u) then perform public.fail('not_member'); end if;
  select leaderboard_enabled into enabled from public.group_settings where group_id = p_group;
  if not enabled and gr.status <> 'revealed' then perform public.fail('leaderboard_hidden'); end if;
  return coalesce((select jsonb_agg(row_to_json(x)::jsonb order by x.rank, x.display_name) from (
    select m.user_id, p.display_name, p.avatar_path, coalesce(sum(l.points),0)::int points,
           rank() over (order by coalesce(sum(l.points),0) desc)::int rank,
           (select count(*) from public.tasks t where t.group_id = p_group and t.receiver_id = m.user_id and t.status = 'approved')::int tasks_done,
           m.user_id = u is_me
      from public.group_members m join public.profiles p on p.id = m.user_id
      left join public.points_ledger l on l.group_id = m.group_id and l.user_id = m.user_id
     where m.group_id = p_group and m.status = 'active'
     group by m.user_id, p.display_name, p.avatar_path) x), '[]'::jsonb);
end $$;

-- Grand Reveal results. Visibility per final_history_visibility: 'involved' = pairings the viewer was part of; 'group' = all.
create or replace function public.get_reveal(p_group uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.require_user(); gr record; vis text;
begin
  select * into gr from public.groups where id = p_group;
  if not found or not exists (select 1 from public.group_members where group_id = p_group and user_id = u) then perform public.fail('not_member'); end if;
  if gr.status <> 'revealed' then perform public.fail('not_revealed'); end if;
  select final_history_visibility into vis from public.group_settings where group_id = p_group;
  return jsonb_build_object(
    'pairings', coalesce((select jsonb_agg(jsonb_build_object('round_no', r.round_no, 'alias', si.alias,
                    'chris', jsonb_build_object('id', g.id, 'display_name', g.display_name, 'avatar_path', g.avatar_path),
                    'child', jsonb_build_object('id', c.id, 'display_name', c.display_name, 'avatar_path', c.avatar_path),
                    'tasks_approved', (select count(*) from public.tasks t where t.assignment_id = a.id and t.status = 'approved'))
                    order by r.round_no, g.display_name)
        from public.assignments a join public.rounds r on r.id = a.round_id join public.secret_identities si on si.assignment_id = a.id
        join public.profiles g on g.id = a.giver_id join public.profiles c on c.id = a.receiver_id
       where a.group_id = p_group and a.status = 'active' and (vis = 'group' or a.giver_id = u or a.receiver_id = u)), '[]'::jsonb),
    'my_guesses', coalesce((select jsonb_agg(jsonb_build_object('round_no', r.round_no, 'guessed', p.display_name, 'is_correct', gs.is_correct,
                    'scored', exists (select 1 from public.points_ledger l where l.source_type = 'guess' and l.source_id = gs.id)) order by r.round_no, gs.attempt_no)
        from public.guesses gs join public.rounds r on r.id = gs.round_id join public.profiles p on p.id = gs.guessed_user_id
       where gs.group_id = p_group and gs.guesser_id = u), '[]'::jsonb),
    'leaderboard', public.get_leaderboard(p_group),
    'achievements', coalesce((select jsonb_agg(jsonb_build_object('user_id', ua.user_id, 'achievement_id', ua.achievement_id, 'name', d.name, 'icon', d.icon))
        from public.user_achievements ua join public.achievement_definitions d on d.id = ua.achievement_id where ua.group_id = p_group), '[]'::jsonb));
end $$;

create or replace function public.get_conversations(p_group uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.require_user();
begin
  if not exists (select 1 from public.group_members where group_id = p_group and user_id = u) then perform public.fail('not_member'); end if;
  return coalesce((select jsonb_agg(x order by (x->>'last_at') desc nulls last) from (
    select jsonb_build_object('id', c.id, 'kind', c.kind, 'role', cm.role, 'muted', cm.muted,
      'round_no', r.round_no,
      'title', case when c.kind = 'group' then gr.name
                    when cm.role = 'chris' then (select p.display_name from public.profiles p where p.id = a.receiver_id)
                    when exists (select 1 from public.identity_reveals ir where ir.assignment_id = a.id)
                         then (select p.display_name from public.profiles p where p.id = a.giver_id)
                    else si.alias end,
      'revealed', c.kind = 'pair' and exists (select 1 from public.identity_reveals ir where ir.assignment_id = a.id),
      'subtitle', case when c.kind = 'group' then 'Group chat' when cm.role = 'chris' then 'Your child · you are ' || si.alias else 'Your Chris' end,
      'last_message', lm.body, 'last_at', lm.created_at,
      'unread', (select count(*) from public.messages m where m.conversation_id = c.id and m.created_at > coalesce(cm.last_read_at, '-infinity')
                   and not exists (select 1 from public.message_authors ma where ma.message_id = m.id and ma.author_id = u))) x
      from public.conversation_members cm join public.conversations c on c.id = cm.conversation_id join public.groups gr on gr.id = c.group_id
      left join public.assignments a on a.id = c.assignment_id left join public.rounds r on r.id = a.round_id
      left join public.secret_identities si on si.assignment_id = a.id
      left join lateral (select case when m.hidden_at is null then m.body else 'Message hidden' end body, m.created_at from public.messages m
                          where m.conversation_id = c.id order by m.created_at desc limit 1) lm on true
     where cm.user_id = u and c.group_id = p_group and (a.id is null or a.status = 'active')) s(x)), '[]'::jsonb);
end $$;

-- Organizer dashboard: progress and health only. No hidden pairing is ever included.
create or replace function public.admin_overview(p_group uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_organizer(p_group);
  return jsonb_build_object(
    'members', coalesce((select jsonb_agg(jsonb_build_object('user_id', m.user_id, 'display_name', p.display_name, 'role', m.role, 'status', m.status, 'joined_at', m.joined_at) order by m.joined_at)
        from public.group_members m join public.profiles p on p.id = m.user_id where m.group_id = p_group), '[]'::jsonb),
    'join_requests', coalesce((select jsonb_agg(jsonb_build_object('id', j.id, 'user_id', j.user_id, 'display_name', p.display_name, 'created_at', j.created_at))
        from public.join_requests j join public.profiles p on p.id = j.user_id where j.group_id = p_group and j.status = 'pending'), '[]'::jsonb),
    'invitations', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'code', i.code, 'uses', i.uses, 'max_uses', i.max_uses, 'expires_at', i.expires_at, 'revoked', i.revoked_at is not null))
        from public.group_invitations i where i.group_id = p_group), '[]'::jsonb),
    'rounds', coalesce((select jsonb_agg(jsonb_build_object('round_no', r.round_no, 'status', r.status, 'starts_at', r.starts_at, 'ends_at', r.ends_at,
            'tasks_sent', (select count(*) from public.tasks t where t.round_id = r.id),
            'tasks_approved', (select count(*) from public.tasks t where t.round_id = r.id and t.status = 'approved'),
            'guesses', (select count(distinct guesser_id) from public.guesses gs where gs.round_id = r.id)) order by r.round_no)
        from public.rounds r where r.group_id = p_group), '[]'::jsonb),
    'open_reports', (select count(*) from public.reports where group_id = p_group and status = 'open'));
end $$;
