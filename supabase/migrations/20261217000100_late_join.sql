-- Late admission is serialized with the game clock by the group row lock.
-- Scheduled round_members without group membership are reserved seats.
create or replace function private.can_invite(g uuid) returns boolean
language sql stable security definer set search_path = '' as $$
 select exists (select from public.groups x where x.id=g and
   (x.status in ('draft','scheduled') or (x.status in ('active','paused') and
    exists (select from public.rounds where group_id=g and status='scheduled'))));
$$;

create or replace function private.reserved(g uuid, player uuid) returns bigint
language sql stable security definer set search_path = '' as $$
 select count(distinct rm.user_id) from public.round_members rm
 join public.rounds r on r.id=rm.round_id
 where r.group_id=g and r.status='scheduled' and rm.active
 and (player is null or rm.user_id=player)
 and not exists (select from public.group_members m where m.group_id=g and m.user_id=rm.user_id);
$$;

-- Choose one unused giver and receiver per unopened round before changing anything.
-- Retry bounded random paths. Unique indexes remain the final guard against repeats.
create or replace function private.reserve_rounds(g uuid, player uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  ids uuid[]; src uuid[]; dst uuid[]; names text[]; n int; k int:=0;
  edge record; aid uuid; cid uuid; rid uuid;
begin
  if exists (select from public.group_members where group_id=g and user_id=player)
    or not exists (select from public.profiles where id=player and deleted_at is null)
    then perform public.fail('removed_from_group'); end if;
  if exists (select from public.groups x join public.rounds r on r.group_id=x.id
    where x.id=g and x.status='active' and r.status='scheduled' and r.starts_at<=public.app_now())
    then perform public.fail('round_changing'); end if;
  select count(*) into n from public.rounds where group_id=g and status='scheduled';
  if n=0 then perform public.fail('game_started'); end if;
  for attempt in 1..32 loop
    ids:='{}'; src:='{}'; dst:='{}';
    for rid in select id from public.rounds where group_id=g and status='scheduled' and opened_at is null order by round_no loop
      select a.* into edge from public.assignments a
        join public.conversations c on c.assignment_id=a.id
        where a.round_id=rid and a.group_id=g and a.status='active'
          and a.giver_id<>all(src) and a.receiver_id<>all(dst)
          and not exists (select from public.identity_reveals where assignment_id=a.id)
          and not exists (select from public.tasks where assignment_id=a.id)
          and not exists (select from public.messages where conversation_id=c.id)
        order by extensions.gen_random_bytes(8) limit 1;
      exit when not found;
      ids:=array_append(ids,edge.id);
      src:=array_append(src,edge.giver_id);
      dst:=array_append(dst,edge.receiver_id);
    end loop;
    exit when cardinality(ids)=n;
  end loop;
  if cardinality(ids)<>n then perform public.fail('late_pairing_unavailable'); end if;
  select array_agg(q.label) into names from (
    select a.word||' '||b.word label from public.alias_words a cross join public.alias_words b
    where a.kind='adjective' and b.kind='noun' and not exists
      (select from public.secret_identities si where si.group_id=g and si.alias=a.word||' '||b.word)
    order by extensions.gen_random_bytes(8) limit n) q;
  if coalesce(cardinality(names),0)<n then perform public.fail('alias_pool_exhausted'); end if;
  for edge in select * from public.assignments where id=any(ids) for update loop
    k:=k+1;
    insert into public.round_members(round_id,user_id) values(edge.round_id,player);
    update public.assignments set receiver_id=player where id=edge.id;
    update public.conversation_members cm set user_id=player, muted=false,last_read_at=null
      from public.conversations c where c.assignment_id=edge.id and cm.conversation_id=c.id
      and cm.user_id=edge.receiver_id and cm.role='child';
    if not found then perform public.fail('late_pairing_unavailable'); end if;
    insert into public.assignments(group_id,round_id,giver_id,receiver_id)
      values(g,edge.round_id,player,edge.receiver_id) returning id into aid;
    insert into public.secret_identities(group_id,round_id,assignment_id,user_id,alias)
      values(g,edge.round_id,aid,player,names[k]);
    insert into public.conversations(group_id,kind,assignment_id) values(g,'pair',aid) returning id into cid;
    insert into public.conversation_members(conversation_id,user_id,role)
      values(cid,player,'chris'),(cid,edge.receiver_id,'child');
  end loop;
end $$;

create or replace function private.close_invites(g uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare who uuid;
begin
  update public.group_invitations set revoked_at=public.app_now() where group_id=g and revoked_at is null;
  for who in update public.join_requests set status='declined',decided_at=public.app_now()
      where group_id=g and status='pending' returning user_id loop
    perform public.notify(who,g,'join_decided','Joining closed','There are no more rounds to join.',null);
  end loop;
end $$;

revoke all on function private.close_invites(uuid),private.reserve_rounds(uuid,uuid),
 private.can_invite(uuid),private.reserved(uuid,uuid) from public,anon,authenticated,service_role;

create or replace function public.create_invitation(p_group uuid, p_expires_at timestamptz default null, p_max_uses int default null) returns text
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_organizer(p_group); c text;
begin
  perform 1 from public.groups where id=p_group for update;
  if not private.can_invite(p_group) then perform public.fail('game_started'); end if;
  c := public.new_invite_code();
  insert into public.group_invitations (group_id, code, created_by, expires_at, max_uses) values (p_group, c, u, p_expires_at, p_max_uses);
  perform public.audit(p_group, 'invitation_created');
  return c;
end $$;

create or replace function public.preview_invitation(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare inv public.group_invitations; r jsonb;
begin
  perform public.require_user();
  inv := public.valid_invitation(p_code);
  if not private.can_invite(inv.group_id) then perform public.fail('game_started'); end if;
  select jsonb_build_object('group_id', g.id, 'name', g.name, 'description', g.description, 'status', g.status,
           'starts_at', g.starts_at, 'reveal_at', g.reveal_at, 'organizer', p.display_name,
           'member_count', (select count(*) from public.group_members m where m.group_id = g.id and m.status = 'active'),
           'requires_approval', s.requires_approval or g.status in ('active','paused'), 'round_count', s.round_count, 'round_hours', s.round_hours)
    into r
    from public.groups g join public.profiles p on p.id = g.organizer_id join public.group_settings s on s.group_id = g.id
   where g.id = inv.group_id;
  return r;
end $$;

create or replace function public.join_group(p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); inv public.group_invitations; gr record; st record; n int;
begin
  inv := public.valid_invitation(p_code);
  select * into gr from public.groups where id = inv.group_id for update;
  perform 1 from public.group_invitations where id=inv.id for update;
  inv:=public.valid_invitation(p_code);
  if not private.can_invite(gr.id) then perform public.fail('game_started'); end if;
  if public.is_group_member(gr.id, u) then return jsonb_build_object('status','already_member','group_id',gr.id); end if;
  if exists (select 1 from public.group_members where group_id = gr.id and user_id = u and status = 'removed') then
    perform public.fail('removed_from_group');
  end if;
  if private.reserved(gr.id,u)>0 then return jsonb_build_object('status','reserved','group_id',gr.id); end if;
  if exists(select from public.join_requests where group_id=gr.id and user_id=u and status='pending')
    then return jsonb_build_object('status','pending','group_id',gr.id); end if;
  select * into st from public.group_settings where group_id = gr.id;
  select count(*) into n from public.group_members where group_id = gr.id and status = 'active';
  if n + private.reserved(gr.id,null) >= (select max_participants from public.engine_config) then perform public.fail('group_full'); end if;
  update public.group_invitations set uses = uses + 1 where id = inv.id;
  if st.requires_approval or gr.status in ('active','paused') then
    insert into public.join_requests (group_id, user_id) values (gr.id, u) on conflict do nothing;
    perform public.notify(gr.organizer_id, gr.id, 'join_request', 'New join request',
                          (select display_name from public.profiles where id = u) || ' wants to join ' || gr.name, '/g/' || gr.id || '/admin/participants');
    perform public.audit(gr.id, 'join_requested');
    return jsonb_build_object('status','pending','group_id',gr.id);
  end if;
  perform public.add_member(gr.id, u);
  perform public.audit(gr.id, 'member_joined', jsonb_build_object('user_id', u));
  return jsonb_build_object('status','joined','group_id',gr.id);
end $$;

create or replace function public.decide_join_request(p_request uuid, p_approve boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare jr record; u uuid; gr record;
begin
  select * into gr from public.groups where id=(select group_id from public.join_requests where id=p_request) for update;
  select * into jr from public.join_requests where id = p_request for update;
  if not found then perform public.fail('not_found'); end if;
  u := public.require_organizer(jr.group_id);
  if jr.status <> 'pending' then perform public.fail('already_decided'); end if;

  if p_approve then
    if not private.can_invite(gr.id) then perform public.fail('game_started'); end if;
    if (select count(*) from public.group_members where group_id = gr.id and status = 'active') + private.reserved(gr.id,null) >= (select max_participants from public.engine_config) then
      perform public.fail('group_full');
    end if;
    if gr.status in ('active','paused') then
      perform private.reserve_rounds(gr.id,jr.user_id);
    else
      perform public.add_member(gr.id,jr.user_id);
    end if;
  end if;
  update public.join_requests set status = case when p_approve then 'approved' else 'declined' end, decided_at = public.app_now(), decided_by = u where id = p_request;
  perform public.notify(jr.user_id, gr.id, 'join_decided', case when p_approve then 'You''re in!' else 'Join request declined' end,
                        case when p_approve and gr.status in ('active','paused') then 'You join ' || gr.name || ' when the next round starts.' when p_approve then 'Welcome to ' || gr.name else 'The organizer of ' || gr.name || ' declined your request' end,
                        case when p_approve and gr.status='scheduled' then '/g/' || gr.id || '/lobby' else null end);
  perform public.audit(gr.id, case when p_approve then 'join_approved' else 'join_declined' end, jsonb_build_object('user_id', jr.user_id));
end $$;

create or replace function public.do_start_game(p_group uuid, p_manual boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare gr record; st record; n int; rounds int; start_at timestamptz;
begin
  select * into gr from public.groups where id = p_group for update;
  if gr.status <> 'scheduled' then perform public.fail('invalid_state'); end if;
  select * into st from public.group_settings where group_id = p_group;
  select count(*) into n from public.group_members where group_id = p_group and status = 'active';
  if n < (select min_participants from public.engine_config) then perform public.fail('not_enough_players', n::text); end if;
  rounds := least(st.round_count, n - 1);
  start_at := case when p_manual then public.app_now() else gr.starts_at end;
  perform public.allocate_game(p_group, start_at, rounds, st.round_hours);
  update public.groups set status = 'active', starts_at = start_at,
         ends_at = start_at + make_interval(hours => rounds * st.round_hours),
         reveal_at = greatest(reveal_at, start_at + make_interval(hours => rounds * st.round_hours))
   where id = p_group;
  perform public.audit(p_group, 'game_started', jsonb_build_object('players', n, 'rounds', rounds, 'requested_rounds', st.round_count, 'manual', p_manual));
  perform public.log_job('start_game', p_group, p_group, 'done', jsonb_build_object('players', n, 'rounds', rounds));
end $$;

create or replace function public.activate_round(p_round uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r record; gname text; who uuid;
begin
  update public.rounds set status = 'active', opened_at = public.app_now() where id = p_round and status = 'scheduled' returning * into r;
  if not found then return; end if;
  -- A removed player always has a membership row and cannot be reactivated here.
  for who in select rm.user_id from public.round_members rm join public.profiles p on p.id=rm.user_id
     where rm.round_id=r.id and rm.active and p.deleted_at is null
       and not exists(select from public.group_members m where m.group_id=r.group_id and m.user_id=rm.user_id)
       and exists(select from public.join_requests j where j.group_id=r.group_id and j.user_id=rm.user_id and j.status='approved')
  loop
    perform public.add_member(r.group_id,who);
    perform public.audit(r.group_id,'member_joined',jsonb_build_object('user_id',who,'round',r.round_no));
  end loop;
  if not private.can_invite(r.group_id) then perform private.close_invites(r.group_id); end if;
  select name into gname from public.groups where id = r.group_id;
  insert into public.notifications (user_id, group_id, kind, title, body, route, push_status, dedupe_key)
  select rm.user_id, r.group_id, 'round_started', 'Round ' || r.round_no || ' has begun',
         'Meet your new child and your new secret name in ' || gname || '.', '/g/' || r.group_id,
         case when coalesce((p.notification_prefs->>'round')::boolean, true) then 'pending' else 'skipped' end,
         'round_started:' || r.id
    from public.round_members rm join public.profiles p on p.id = rm.user_id
   where rm.round_id = r.id and rm.active and p.deleted_at is null
  on conflict (user_id, dedupe_key) do nothing;
  perform public.log_job('activate_round', r.group_id, r.id, 'done');
end $$;

create or replace function public.do_end_game(p_group uuid, p_early boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare gr record; rr record;
begin
  select * into gr from public.groups where id = p_group for update;
  if gr.status not in ('active','paused') then return; end if;
  perform private.close_invites(p_group);
  for rr in update public.join_requests j set status='cancelled'
    where j.group_id=p_group and j.status='approved' and private.reserved(p_group,j.user_id)>0
    returning j.user_id loop
    perform public.notify(rr.user_id,p_group,'join_decided','Game ended','The game ended before your first round.',null);
  end loop;
  for rr in select id, status from public.rounds where group_id = p_group and status <> 'closed' order by round_no loop
    if rr.status = 'scheduled' then
      -- never played: void its pairings so the reveal does not expose unplayed allocations
      update public.assignments set status = 'void' where round_id = rr.id;
      update public.rounds set status = 'closed', closed_at = public.app_now() where id = rr.id;
    else
      perform public.close_round(rr.id);
    end if;
  end loop;
  update public.groups set status = 'ended', paused_at = null,
         ends_at = case when p_early then public.app_now() else ends_at end,
         reveal_at = case when p_early then public.app_now() else reveal_at end
   where id = p_group;
  perform public.notify_group(p_group, 'game_ended', 'The game has ended',
           case when p_early then 'The organizer ended the game. The Grand Reveal is starting.' else 'All rounds are done. Get ready for the Grand Reveal.' end,
           '/g/' || p_group, 'game_ended:' || p_group);
  perform public.audit(p_group, case when p_early then 'game_ended_early' else 'game_ended' end);
  perform public.log_job('end_game', p_group, p_group, 'done');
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
     where cm.user_id = u and c.group_id = p_group and (a.id is null or (a.status = 'active' and r.opened_at is not null))) s(x)), '[]'::jsonb);
end $$;

-- Preserve the removed-member checks installed by migration 012.
do $$
declare f text:=pg_get_functiondef('public.get_round_view(uuid,uuid)'::regprocedure);
begin
  if position('if rd.id is not null then' in f)=0 then raise exception 'Unexpected round view'; end if;
  execute replace(f,'if rd.id is not null then','if rd.id is not null and rd.opened_at is not null then');
end $$;

create policy opened_assignment on public.assignments as restrictive for select to authenticated
 using (exists(select from public.rounds r where r.id=round_id and r.opened_at is not null));
create policy opened_alias on public.secret_identities as restrictive for select to authenticated
 using (exists(select from public.rounds r where r.id=round_id and r.opened_at is not null));

create or replace function private.chat_open(c_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
 select exists(select from public.conversations c join public.conversation_members cm on cm.conversation_id=c.id
   left join public.assignments a on a.id=c.assignment_id left join public.rounds r on r.id=a.round_id
   where c.id=c_id and cm.user_id=auth.uid() and (c.kind='group' or r.opened_at is not null));
$$;
revoke all on function private.chat_open(uuid) from public,anon;
grant execute on function private.chat_open(uuid) to authenticated;
create policy opened_conversation on public.conversations as restrictive for select to authenticated using(private.chat_open(id));
create policy opened_chat_member on public.conversation_members as restrictive for select to authenticated using(private.chat_open(conversation_id));

-- Cached IDs must never allow sending into an unopened pair chat.
create or replace function public.send_message(p_conversation uuid, p_body text, p_client_id uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); c record; cm record; gst text; mid uuid; existing record; maxlen int; other record;
begin
  select * into c from public.conversations where id = p_conversation;
  select * into cm from public.conversation_members where conversation_id = p_conversation and user_id = u;
  if c.id is null or cm.user_id is null then perform public.fail('not_found'); end if;
  if not public.is_group_member(c.group_id, u) then perform public.fail('not_member'); end if;
  if not private.chat_open(p_conversation) then perform public.fail('chat_closed'); end if;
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
