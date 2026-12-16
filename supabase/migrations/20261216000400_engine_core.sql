-- CHRISMA CHRIS · 0400 · Engine core: helpers, group lifecycle, allocation, scheduler, Grand Reveal.
-- Every function is SECURITY DEFINER with an empty search_path and fully-qualified names.
-- Server time (public.app_now) is the only clock. Client-supplied scores, identities and deadlines are never accepted.

-- ───────────── helpers ─────────────
create or replace function public.require_user() returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := auth.uid();
begin
  if u is null then perform public.fail('not_authenticated'); end if;
  if not exists (select 1 from public.profiles p where p.id = u and p.deleted_at is null) then
    perform public.fail('profile_missing');
  end if;
  return u;
end $$;

create or replace function public.is_group_member(g uuid, u uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.group_members m where m.group_id = g and m.user_id = u and m.status = 'active');
$$;

create or replace function public.is_group_organizer(g uuid, u uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.group_members m where m.group_id = g and m.user_id = u and m.status = 'active' and m.role = 'organizer');
$$;

create or replace function public.shares_group(other uuid, u uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.group_members a join public.group_members b on b.group_id = a.group_id
                 where a.user_id = u and b.user_id = other and a.status = 'active' and b.status in ('active','removed','left'));
$$;

create or replace function public.require_organizer(g uuid) returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.require_user();
begin
  if not public.is_group_organizer(g, u) then perform public.fail('not_organizer'); end if;
  return u;
end $$;

-- Queue a notification. Push is skipped (inbox only) when the user turned that category off.
create or replace function public.notify(p_user uuid, p_group uuid, p_kind text, p_title text, p_body text,
                                         p_route text default null, p_dedupe text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare pref_key text; prefs jsonb; push text := 'pending';
begin
  pref_key := case
    when p_kind in ('round_started','round_ending','reminder') then 'round'
    when p_kind in ('task_received','task_updated','task_reviewed') then 'task'
    when p_kind = 'message' then 'message'
    when p_kind in ('grand_reveal','identity_revealed') then 'reveal'
    else null end;
  select notification_prefs into prefs from public.profiles where id = p_user and deleted_at is null;
  if not found then return; end if;
  if pref_key is not null and coalesce((prefs->>pref_key)::boolean, true) = false then push := 'skipped'; end if;
  insert into public.notifications (user_id, group_id, kind, title, body, route, push_status, dedupe_key)
  values (p_user, p_group, p_kind, left(p_title, 80), left(p_body, 200), p_route, push, p_dedupe)
  on conflict (user_id, dedupe_key) do nothing;
end $$;

create or replace function public.notify_group(p_group uuid, p_kind text, p_title text, p_body text,
                                               p_route text default null, p_dedupe text default null, p_except uuid default null) returns void
language plpgsql security definer set search_path = '' as $$
declare m record;
begin
  for m in select user_id from public.group_members where group_id = p_group and status = 'active' and user_id is distinct from p_except loop
    perform public.notify(m.user_id, p_group, p_kind, p_title, p_body, p_route, p_dedupe);
  end loop;
end $$;

create or replace function public.log_job(p_job text, p_group uuid, p_ref uuid, p_status text, p_details jsonb default '{}'::jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.scheduled_jobs (job, group_id, ref_id, status, details) values (p_job, p_group, p_ref, p_status, coalesce(p_details,'{}'::jsonb))
  on conflict do nothing;
$$;

create or replace function public.new_invite_code() returns text
language plpgsql volatile security definer set search_path = '' as $$
declare prefixes text[] := array['SNOW','STAR','BELL','PINE','GIFT','HOLY','JOLY','NOEL','FROS','GLOW','MINT','PLUM'];
        c text; i int := 0;
begin
  loop
    c := prefixes[public.secure_random_int(array_length(prefixes,1)) + 1] || '-' || lpad(public.secure_random_int(10000)::text, 4, '0');
    exit when not exists (select 1 from public.group_invitations where code = c);
    i := i + 1; if i > 50 then perform public.fail('invite_code_exhausted'); end if;
  end loop;
  return c;
end $$;

create or replace function public.valid_categories() returns text[]
language sql immutable set search_path = '' as $$
  select array['Fun','Creativity','Music','Movies','Comedy','College life','Friendship','Photography','Acting','Singing','Dancing','Drawing','Puzzles','Engineering','Kindness','Storytelling','General challenges'];
$$;

-- Apply a settings document onto a group_settings row (only known keys; types validated by table constraints).
create or replace function public.apply_settings(g uuid, s jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if s is null then return; end if;
  update public.group_settings set
    round_count = coalesce((s->>'round_count')::int, round_count),
    round_hours = coalesce((s->>'round_hours')::int, round_hours),
    task_limit = case when s ? 'task_limit' then (s->>'task_limit')::int else task_limit end,
    reveal_policy = coalesce(s->>'reveal_policy', reveal_policy),
    points_task = coalesce((s->>'points_task')::int, points_task),
    points_guess = coalesce((s->>'points_guess')::int, points_guess),
    guess_attempts = coalesce((s->>'guess_attempts')::int, guess_attempts),
    guessing_enabled = coalesce((s->>'guessing_enabled')::boolean, guessing_enabled),
    leaderboard_enabled = coalesce((s->>'leaderboard_enabled')::boolean, leaderboard_enabled),
    requires_approval = coalesce((s->>'requires_approval')::boolean, requires_approval),
    review_after_deadline = coalesce((s->>'review_after_deadline')::boolean, review_after_deadline),
    final_history_visibility = coalesce(s->>'final_history_visibility', final_history_visibility),
    achievements_enabled = coalesce((s->>'achievements_enabled')::boolean, achievements_enabled)
  where group_id = g;
exception when invalid_text_representation or check_violation or numeric_value_out_of_range then
  perform public.fail('invalid_settings', sqlerrm);
end $$;

-- ───────────── group creation & membership ─────────────
create or replace function public.create_group(p_name text, p_description text, p_timezone text,
                                               p_starts_at timestamptz, p_reveal_at timestamptz,
                                               p_settings jsonb default '{}'::jsonb, p_publish boolean default true) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); g uuid; st record; code text; ends timestamptz;
begin
  if p_starts_at is null or p_starts_at < public.app_now() then perform public.fail('start_in_past'); end if;
  if (select count(*) from public.group_members m join public.groups gr on gr.id = m.group_id
      where m.user_id = u and m.role = 'organizer' and gr.status in ('draft','scheduled','active','paused')) >= 5 then
    perform public.fail('too_many_open_groups');
  end if;
  insert into public.groups (name, description, organizer_id, timezone, status, starts_at, ends_at, reveal_at)
  values (btrim(p_name), nullif(btrim(p_description),''), u, coalesce(p_timezone,'Asia/Kolkata'),
          case when p_publish then 'scheduled' else 'draft' end, p_starts_at, p_starts_at + interval '1 hour', greatest(p_reveal_at, p_starts_at + interval '1 hour'))
  returning id into g;
  insert into public.group_settings (group_id) values (g);
  perform public.apply_settings(g, p_settings);
  select * into st from public.group_settings where group_id = g;
  ends := p_starts_at + make_interval(hours => st.round_count * st.round_hours);
  if p_reveal_at is null or p_reveal_at < ends then perform public.fail('reveal_before_end', ends::text); end if;
  update public.groups set ends_at = ends, reveal_at = p_reveal_at where id = g;
  insert into public.group_members (group_id, user_id, role) values (g, u, 'organizer');
  with c as (insert into public.conversations (group_id, kind) values (g, 'group') returning id)
  insert into public.conversation_members (conversation_id, user_id, role) select id, u, 'member' from c;
  code := public.new_invite_code();
  insert into public.group_invitations (group_id, code, created_by) values (g, code, u);
  perform public.audit(g, 'group_created', jsonb_build_object('settings', to_jsonb(st) - 'group_id' - 'updated_at'));
  return jsonb_build_object('group_id', g, 'invite_code', code);
end $$;

create or replace function public.publish_group(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_organizer(p_group);
  update public.groups set status = 'scheduled' where id = p_group and status = 'draft';
  if not found then perform public.fail('invalid_state'); end if;
  perform public.audit(p_group, 'group_published');
end $$;

create or replace function public.update_group(p_group uuid, p_name text default null, p_description text default null,
                                               p_starts_at timestamptz default null, p_reveal_at timestamptz default null,
                                               p_settings jsonb default null) returns void
language plpgsql security definer set search_path = '' as $$
declare gr record; st record; ends timestamptz;
begin
  perform public.require_organizer(p_group);
  select * into gr from public.groups where id = p_group for update;
  if gr.status not in ('draft','scheduled') then perform public.fail('settings_locked'); end if;
  if p_starts_at is not null and p_starts_at < public.app_now() then perform public.fail('start_in_past'); end if;
  perform public.apply_settings(p_group, p_settings);
  select * into st from public.group_settings where group_id = p_group;
  ends := coalesce(p_starts_at, gr.starts_at) + make_interval(hours => st.round_count * st.round_hours);
  if coalesce(p_reveal_at, gr.reveal_at) < ends then perform public.fail('reveal_before_end', ends::text); end if;
  update public.groups set name = coalesce(btrim(p_name), name),
         description = case when p_description is null then description else nullif(btrim(p_description),'') end,
         starts_at = coalesce(p_starts_at, starts_at), ends_at = ends, reveal_at = coalesce(p_reveal_at, reveal_at)
   where id = p_group;
  perform public.audit(p_group, 'group_updated', coalesce(p_settings, '{}'::jsonb));
end $$;

create or replace function public.create_invitation(p_group uuid, p_expires_at timestamptz default null, p_max_uses int default null) returns text
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_organizer(p_group); c text;
begin
  if (select status from public.groups where id = p_group) not in ('draft','scheduled') then perform public.fail('game_started'); end if;
  c := public.new_invite_code();
  insert into public.group_invitations (group_id, code, created_by, expires_at, max_uses) values (p_group, c, u, p_expires_at, p_max_uses);
  perform public.audit(p_group, 'invitation_created');
  return c;
end $$;

create or replace function public.revoke_invitation(p_invitation uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare g uuid;
begin
  select group_id into g from public.group_invitations where id = p_invitation;
  if g is null then perform public.fail('not_found'); end if;
  perform public.require_organizer(g);
  update public.group_invitations set revoked_at = coalesce(revoked_at, public.app_now()) where id = p_invitation;
  perform public.audit(g, 'invitation_revoked');
end $$;

create or replace function public.valid_invitation(p_code text) returns public.group_invitations
language plpgsql stable security definer set search_path = '' as $$
declare inv public.group_invitations;
begin
  select * into inv from public.group_invitations where code = upper(btrim(p_code));
  if not found or inv.revoked_at is not null or (inv.expires_at is not null and inv.expires_at < public.app_now())
     or (inv.max_uses is not null and inv.uses >= inv.max_uses) then
    perform public.fail('invalid_code');
  end if;
  return inv;
end $$;

create or replace function public.preview_invitation(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare inv public.group_invitations; r jsonb;
begin
  perform public.require_user();
  inv := public.valid_invitation(p_code);
  select jsonb_build_object('group_id', g.id, 'name', g.name, 'description', g.description, 'status', g.status,
           'starts_at', g.starts_at, 'reveal_at', g.reveal_at, 'organizer', p.display_name,
           'member_count', (select count(*) from public.group_members m where m.group_id = g.id and m.status = 'active'),
           'requires_approval', s.requires_approval, 'round_count', s.round_count, 'round_hours', s.round_hours)
    into r
    from public.groups g join public.profiles p on p.id = g.organizer_id join public.group_settings s on s.group_id = g.id
   where g.id = inv.group_id;
  return r;
end $$;

create or replace function public.add_member(p_group uuid, p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.group_members (group_id, user_id, role, status) values (p_group, p_user, 'participant', 'active')
  on conflict (group_id, user_id) do update set status = 'active', left_at = null, joined_at = public.app_now();
  insert into public.conversation_members (conversation_id, user_id, role)
  select c.id, p_user, 'member' from public.conversations c where c.group_id = p_group and c.kind = 'group'
  on conflict do nothing;
end $$;

create or replace function public.join_group(p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); inv public.group_invitations; gr record; st record; n int;
begin
  inv := public.valid_invitation(p_code);
  select * into gr from public.groups where id = inv.group_id for update;
  if gr.status not in ('draft','scheduled') then perform public.fail('game_started'); end if;
  if public.is_group_member(gr.id, u) then return jsonb_build_object('status','already_member','group_id',gr.id); end if;
  if exists (select 1 from public.group_members where group_id = gr.id and user_id = u and status = 'removed') then
    perform public.fail('removed_from_group');
  end if;
  select * into st from public.group_settings where group_id = gr.id;
  select count(*) into n from public.group_members where group_id = gr.id and status = 'active';
  if n >= (select max_participants from public.engine_config) then perform public.fail('group_full'); end if;
  update public.group_invitations set uses = uses + 1 where id = inv.id;
  if st.requires_approval then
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
  select * into jr from public.join_requests where id = p_request for update;
  if not found then perform public.fail('not_found'); end if;
  u := public.require_organizer(jr.group_id);
  if jr.status <> 'pending' then perform public.fail('already_decided'); end if;
  select * into gr from public.groups where id = jr.group_id for update;
  if p_approve then
    if gr.status not in ('draft','scheduled') then perform public.fail('game_started'); end if;
    if (select count(*) from public.group_members where group_id = gr.id and status = 'active') >= (select max_participants from public.engine_config) then
      perform public.fail('group_full');
    end if;
    perform public.add_member(gr.id, jr.user_id);
  end if;
  update public.join_requests set status = case when p_approve then 'approved' else 'declined' end, decided_at = public.app_now(), decided_by = u where id = p_request;
  perform public.notify(jr.user_id, gr.id, 'join_decided', case when p_approve then 'You''re in!' else 'Join request declined' end,
                        case when p_approve then 'Welcome to ' || gr.name else 'The organizer of ' || gr.name || ' declined your request' end,
                        case when p_approve then '/g/' || gr.id || '/lobby' else null end);
  perform public.audit(gr.id, case when p_approve then 'join_approved' else 'join_declined' end, jsonb_build_object('user_id', jr.user_id));
end $$;

-- Remove someone from the game. Before start: simple removal. After start: their unfinished pairings are voided
-- (D-07: their child has no Chris for those rounds and vice versa). Never reveals any hidden mapping.
create or replace function public.detach_member(p_group uuid, p_user uuid, p_status text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.group_members set status = p_status, left_at = public.app_now() where group_id = p_group and user_id = p_user;
  delete from public.conversation_members cm using public.conversations c
   where cm.conversation_id = c.id and c.group_id = p_group and c.kind = 'group' and cm.user_id = p_user;
  update public.join_requests set status = 'cancelled' where group_id = p_group and user_id = p_user and status = 'pending';
  update public.round_members rm set active = false from public.rounds r
   where rm.round_id = r.id and r.group_id = p_group and r.status <> 'closed' and rm.user_id = p_user;
  update public.tasks t set status = 'cancelled' from public.assignments a, public.rounds r
   where t.assignment_id = a.id and a.round_id = r.id and r.group_id = p_group and r.status <> 'closed'
     and (a.giver_id = p_user or a.receiver_id = p_user) and t.status in ('sent','accepted','submitted','rejected');
  update public.assignments a set status = 'void' from public.rounds r
   where a.round_id = r.id and r.group_id = p_group and r.status <> 'closed' and (a.giver_id = p_user or a.receiver_id = p_user);
end $$;

create or replace function public.leave_group(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.require_user(); gr record;
begin
  select * into gr from public.groups where id = p_group for update;
  if not public.is_group_member(p_group, u) then perform public.fail('not_member'); end if;
  if gr.organizer_id = u then perform public.fail('organizer_cannot_leave'); end if;
  if gr.status = 'revealed' then perform public.fail('game_finished'); end if;
  perform public.detach_member(p_group, u, 'left');
  perform public.audit(p_group, 'member_left', jsonb_build_object('user_id', u));
end $$;

create or replace function public.remove_member(p_group uuid, p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare gr record;
begin
  perform public.require_organizer(p_group);
  select * into gr from public.groups where id = p_group for update;
  if p_user = gr.organizer_id then perform public.fail('cannot_remove_organizer'); end if;
  if not public.is_group_member(p_group, p_user) then perform public.fail('not_member'); end if;
  if gr.status = 'revealed' then perform public.fail('game_finished'); end if;
  perform public.detach_member(p_group, p_user, 'removed');
  perform public.notify(p_user, p_group, 'moderation', 'Removed from group', 'The organizer removed you from ' || gr.name);
  perform public.audit(p_group, 'member_removed', jsonb_build_object('user_id', p_user));
end $$;

-- ───────────── allocation ─────────────
-- Cyclic-offset derangements: members shuffled once (CSPRNG); round r uses a distinct offset o_r in 1..N-1,
-- giver order[i] -> receiver order[(i + o_r) mod N]. Distinct non-zero offsets give: nobody draws themselves,
-- everybody gives exactly once and receives exactly once per round, and no ordered pair repeats in N-1 rounds.
create or replace function public.allocate_game(p_group uuid, p_start timestamptz, p_rounds int, p_hours int) returns void
language plpgsql security definer set search_path = '' as $$
declare members uuid[]; offs int[]; n int; r int; i int; rid uuid; aid uuid; aliases text[]; k int := 1;
begin
  select public.secure_shuffle(array_agg(user_id order by user_id)) into members
    from public.group_members where group_id = p_group and status = 'active';
  n := array_length(members, 1);
  if p_rounds > n - 1 then perform public.fail('too_many_rounds'); end if;
  select array_agg(x order by extensions.gen_random_bytes(8)) into offs from generate_series(1, n - 1) x;
  select array_agg(a.word || ' ' || b.word order by extensions.gen_random_bytes(8)) into aliases
    from public.alias_words a cross join public.alias_words b where a.kind = 'adjective' and b.kind = 'noun';
  if array_length(aliases, 1) < n * p_rounds then perform public.fail('alias_pool_exhausted'); end if;
  for r in 1..p_rounds loop
    insert into public.rounds (group_id, round_no, starts_at, ends_at)
    values (p_group, r, p_start + make_interval(hours => (r - 1) * p_hours), p_start + make_interval(hours => r * p_hours))
    returning id into rid;
    insert into public.round_members (round_id, user_id) select rid, unnest(members);
    for i in 0..n - 1 loop
      insert into public.assignments (group_id, round_id, giver_id, receiver_id)
      values (p_group, rid, members[i + 1], members[((i + offs[r]) % n) + 1]) returning id into aid;
      insert into public.secret_identities (group_id, round_id, assignment_id, user_id, alias)
      values (p_group, rid, aid, members[i + 1], aliases[k]);
      k := k + 1;
      with c as (insert into public.conversations (group_id, kind, assignment_id) values (p_group, 'pair', aid) returning id)
      insert into public.conversation_members (conversation_id, user_id, role)
      select c.id, members[i + 1], 'chris' from c
      union all select c.id, members[((i + offs[r]) % n) + 1], 'child' from c;
    end loop;
  end loop;
end $$;

-- ───────────── lifecycle ─────────────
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
  update public.join_requests set status = 'declined', decided_at = public.app_now() where group_id = p_group and status = 'pending';
  update public.group_invitations set revoked_at = coalesce(revoked_at, public.app_now()) where group_id = p_group;
  update public.groups set status = 'active', starts_at = start_at,
         ends_at = start_at + make_interval(hours => rounds * st.round_hours),
         reveal_at = greatest(reveal_at, start_at + make_interval(hours => rounds * st.round_hours))
   where id = p_group;
  perform public.audit(p_group, 'game_started', jsonb_build_object('players', n, 'rounds', rounds, 'requested_rounds', st.round_count, 'manual', p_manual));
  perform public.log_job('start_game', p_group, p_group, 'done', jsonb_build_object('players', n, 'rounds', rounds));
end $$;

create or replace function public.start_game(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_organizer(p_group);
  perform public.do_start_game(p_group, true);
  perform public.engine_tick_group(p_group);
end $$;

create or replace function public.activate_round(p_round uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r record; gname text;
begin
  update public.rounds set status = 'active', opened_at = public.app_now() where id = p_round and status = 'scheduled' returning * into r;
  if not found then return; end if;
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

create or replace function public.close_round(p_round uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r record; keep_review boolean;
begin
  select * into r from public.rounds where id = p_round for update;
  if r.status = 'closed' then return; end if;
  select review_after_deadline into keep_review from public.group_settings where group_id = r.group_id;
  update public.tasks set status = 'expired'
   where round_id = r.id and (status in ('sent','accepted','rejected') or (status = 'submitted' and not keep_review));
  update public.rounds set status = 'closed', closed_at = public.app_now() where id = r.id;
  perform public.log_job('close_round', r.group_id, r.id, 'done');
end $$;

create or replace function public.do_end_game(p_group uuid, p_early boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare gr record; rr record;
begin
  select * into gr from public.groups where id = p_group for update;
  if gr.status not in ('active','paused') then return; end if;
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

create or replace function public.pause_game(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare gr record;
begin
  perform public.require_organizer(p_group);
  select * into gr from public.groups where id = p_group for update;
  if gr.status <> 'active' then perform public.fail('invalid_state'); end if;
  update public.groups set status = 'paused', paused_at = public.app_now() where id = p_group;
  update public.rounds set status = 'paused' where group_id = p_group and status = 'active';
  perform public.notify_group(p_group, 'game_paused', 'Game paused', 'The organizer paused ' || gr.name || '. The clock is frozen.', '/g/' || p_group);
  perform public.audit(p_group, 'game_paused');
end $$;

create or replace function public.resume_game(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare gr record; d interval;
begin
  perform public.require_organizer(p_group);
  select * into gr from public.groups where id = p_group for update;
  if gr.status <> 'paused' then perform public.fail('invalid_state'); end if;
  d := public.app_now() - gr.paused_at;
  update public.rounds set ends_at = ends_at + d,
         starts_at = case when status = 'scheduled' then starts_at + d else starts_at end,
         status = case when status = 'paused' then 'active' else status end
   where group_id = p_group and status in ('paused','scheduled');
  update public.groups set status = 'active', paused_at = null, ends_at = ends_at + d, reveal_at = reveal_at + d where id = p_group;
  perform public.notify_group(p_group, 'game_resumed', 'Game resumed', gr.name || ' is back on. Deadlines moved by the pause length.', '/g/' || p_group);
  perform public.audit(p_group, 'game_resumed', jsonb_build_object('paused_seconds', extract(epoch from d)::int));
end $$;

create or replace function public.end_game_early(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_organizer(p_group);
  if (select status from public.groups where id = p_group) not in ('active','paused') then perform public.fail('invalid_state'); end if;
  perform public.do_end_game(p_group, true);
  perform public.grand_reveal(p_group);   -- D-05: an early end triggers the reveal immediately
end $$;

-- ───────────── guesses, reveals, ledger ─────────────
-- Evaluate a receiver's guesses for one assignment. Only the latest attempt scores.
create or replace function public.evaluate_guesses(p_assignment uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare a record; pts int; latest record;
begin
  select * into a from public.assignments where id = p_assignment;
  update public.guesses set is_correct = (guessed_user_id = a.giver_id), evaluated_at = public.app_now()
   where round_id = a.round_id and guesser_id = a.receiver_id and evaluated_at is null;
  select * into latest from public.guesses where round_id = a.round_id and guesser_id = a.receiver_id order by attempt_no desc limit 1;
  if found and latest.is_correct then
    select points_guess into pts from public.group_settings where group_id = a.group_id;
    insert into public.points_ledger (group_id, user_id, points, reason, source_type, source_id)
    values (a.group_id, a.receiver_id, pts, 'correct_guess', 'guess', latest.id)
    on conflict (source_type, source_id, user_id) do nothing;
  end if;
end $$;

create or replace function public.reveal_assignment(p_assignment uuid, p_kind text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare a record; ins int;
begin
  select * into a from public.assignments where id = p_assignment;
  insert into public.identity_reveals (group_id, assignment_id, receiver_id, kind, revealed_at)
  values (a.group_id, a.id, a.receiver_id, p_kind, public.app_now()) on conflict (assignment_id) do nothing;
  get diagnostics ins = row_count;
  if ins > 0 then perform public.evaluate_guesses(a.id); end if;
  return ins > 0;
end $$;

create or replace function public.award_achievements(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.user_achievements (group_id, user_id, achievement_id)
  select p_group, x.user_id, x.aid from (
    -- champion: rank 1 (ties share the title, D-06)
    select user_id, 'champion' aid from (
      select m.user_id, rank() over (order by coalesce(sum(l.points),0) desc) rk
        from public.group_members m left join public.points_ledger l on l.group_id = m.group_id and l.user_id = m.user_id
       where m.group_id = p_group and m.status = 'active' group by m.user_id) t where rk = 1 and exists (select 1 from public.points_ledger where group_id = p_group)
    union all
    select distinct user_id, 'detective' from public.points_ledger where group_id = p_group and reason = 'correct_guess'
    union all
    select receiver_id, 'taskmaster' from public.tasks where group_id = p_group and status = 'approved' group by receiver_id having count(*) >= 5
    union all
    select receiver_id, 'creative' from public.tasks where group_id = p_group and status = 'approved' and category in ('Creativity','Music','Drawing')
     group by receiver_id having count(*) >= 3
    union all
    select user_id, 'unstoppable' from (
      select t.receiver_id user_id, r.round_no, r.round_no - row_number() over (partition by t.receiver_id order by r.round_no) grp
        from (select distinct receiver_id, round_id from public.tasks where group_id = p_group and status = 'approved') t
        join public.rounds r on r.id = t.round_id) s
     group by user_id, grp having count(*) >= 4
    union all
    -- master of mystery: gave in at least one round, never identified by a scoring guess, never self-revealed by task
    select m.user_id, 'master' from public.group_members m
     where m.group_id = p_group and m.status = 'active'
       and exists (select 1 from public.assignments a where a.group_id = p_group and a.giver_id = m.user_id and a.status = 'active')
       and not exists (select 1 from public.assignments a join public.identity_reveals ir on ir.assignment_id = a.id and ir.kind = 'task'
                        where a.group_id = p_group and a.giver_id = m.user_id)
       and not exists (select 1 from public.assignments a join public.points_ledger l on l.reason = 'correct_guess' and l.user_id = a.receiver_id
                        join public.guesses gs on gs.id = l.source_id and gs.round_id = a.round_id
                        where a.group_id = p_group and a.giver_id = m.user_id)
  ) x
  join public.group_members gm on gm.group_id = p_group and gm.user_id = x.user_id and gm.status = 'active'
  on conflict do nothing;
end $$;

-- Idempotent Grand Reveal. Safe to call any number of times, concurrently, from cron or from end_game_early.
create or replace function public.grand_reveal(p_group uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare gr record; a record;
begin
  select * into gr from public.groups where id = p_group for update;
  if gr.status = 'revealed' then return false; end if;
  if gr.status <> 'ended' then perform public.fail('invalid_state'); end if;
  update public.tasks set status = 'expired' where group_id = p_group and status = 'submitted';
  for a in select id from public.assignments where group_id = p_group and status = 'active' loop
    perform public.reveal_assignment(a.id, 'grand');
  end loop;
  if (select achievements_enabled from public.group_settings where group_id = p_group) then
    perform public.award_achievements(p_group);
  end if;
  update public.groups set status = 'revealed', results_ready = true where id = p_group;
  perform public.notify_group(p_group, 'grand_reveal', 'The Grand Reveal is here', 'Find out who your Chris was in every round.',
                              '/g/' || p_group || '/reveal/countdown', 'grand_reveal:' || p_group);
  perform public.audit(p_group, 'grand_reveal');
  perform public.log_job('grand_reveal', p_group, p_group, 'done');
  return true;
end $$;

-- ───────────── scheduler ─────────────
create or replace function public.engine_tick_group(p_group uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare gr record; rr record; steps int := 0; progressed boolean := true; t timestamptz;
begin
  while progressed and steps < 500 loop
    progressed := false; t := public.app_now();
    select * into gr from public.groups where id = p_group;
    if gr.status = 'scheduled' and gr.starts_at <= t then
      begin
        perform public.do_start_game(p_group, false); progressed := true;
      exception when sqlstate 'P0001' then
        if sqlerrm = 'not_enough_players' then
          if not exists (select 1 from public.notifications where group_id = p_group and dedupe_key = 'start_blocked:' || p_group) then
            perform public.notify(gr.organizer_id, p_group, 'reminder', 'Game could not start',
                                  'At least ' || (select min_participants from public.engine_config) || ' players are needed. Invite more people, then start the game.',
                                  '/g/' || p_group || '/admin', 'start_blocked:' || p_group);
            perform public.log_job('start_game', p_group, null, 'skipped', jsonb_build_object('reason', sqlerrm));
          end if;
        else raise; end if;
      end;
    elsif gr.status = 'active' then
      select * into rr from public.rounds where group_id = p_group and status = 'active' order by round_no limit 1;
      if found and rr.ends_at <= t then
        perform public.close_round(rr.id); progressed := true;
      elsif not found then
        select * into rr from public.rounds where group_id = p_group and status = 'scheduled' order by round_no limit 1;
        if found and rr.starts_at <= t then perform public.activate_round(rr.id); progressed := true;
        elsif not found then perform public.do_end_game(p_group, false); progressed := true; end if;
      else
        -- reminder two hours before a round closes (once per round)
        if rr.ends_at - t <= interval '2 hours' and rr.ends_at - rr.starts_at > interval '3 hours' then
          insert into public.notifications (user_id, group_id, kind, title, body, route, push_status, dedupe_key)
          select rm.user_id, p_group, 'round_ending', 'Round ' || rr.round_no || ' ends soon', 'Two hours left to finish tasks and send guesses.',
                 '/g/' || p_group,
                 case when coalesce((p.notification_prefs->>'round')::boolean, true) then 'pending' else 'skipped' end, 'round_ending:' || rr.id
            from public.round_members rm join public.profiles p on p.id = rm.user_id
           where rm.round_id = rr.id and rm.active and p.deleted_at is null
          on conflict (user_id, dedupe_key) do nothing;
        end if;
      end if;
    elsif gr.status = 'ended' and gr.reveal_at <= t then
      perform public.grand_reveal(p_group); progressed := true;
    end if;
    if progressed then steps := steps + 1; end if;
  end loop;
  return steps;
end $$;

-- Called by pg_cron every minute. Each group is processed in its own subtransaction and row-locked with
-- SKIP LOCKED, so one failing group never blocks the others and overlapping ticks never double-process.
create or replace function public.engine_tick() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare g record; total int := 0; failed int := 0; groups_seen int := 0; s int; t timestamptz := public.app_now();
begin
  for g in select id from public.groups
            where (status = 'scheduled' and starts_at <= t) or status = 'active' or (status = 'ended' and reveal_at <= t)
            order by starts_at loop
    begin
      perform 1 from public.groups where id = g.id for update skip locked;
      if not found then continue; end if;
      groups_seen := groups_seen + 1;
      s := public.engine_tick_group(g.id);
      total := total + s;
    exception when others then
      failed := failed + 1;
      perform public.log_job('engine_tick', g.id, null, 'failed', jsonb_build_object('error', sqlerrm));
    end;
  end loop;
  return jsonb_build_object('groups', groups_seen, 'steps', total, 'failed', failed, 'at', t);
end $$;
