-- CHRISMA CHRIS — hosted cross-group authorization check that leaves NO data behind (always ends with an exception).
-- Two fictional groups; the organizer of group B attacks group A through 14 RPCs. Expected: CROSS_OK denied=14/14.
do $x$
declare
  u uuid[] := array[gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid()];
  t0 timestamptz := date_trunc('hour', now()) + interval '2 hours';
  ga uuid; gb uuid; code text; rec record; tid uuid; conv uuid; denied int := 0; allowed text := ''; attempts text[]; q text;
begin
  update public.engine_config set allow_time_override = true;
  perform set_config('app.now', (t0 - interval '1 hour')::text, true);
  for i in 1..6 loop
    insert into auth.users (id, email, raw_user_meta_data) values (u[i], 'xg-' || replace(u[i]::text,'-','') || '@test.invalid',
      jsonb_build_object('display_name', 'Cross Player ' || i));
  end loop;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u[1], 'role', 'authenticated')::text, true);
  set local role authenticated;
  ga := (public.create_group('Cross test A', null, 'Asia/Kolkata', t0, t0 + interval '48 hours', '{"round_count":2,"round_hours":24,"requires_approval":false}', true)->>'group_id')::uuid;
  reset role;
  select gi.code into code from public.group_invitations gi where gi.group_id = ga limit 1;
  for i in 2..3 loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub', u[i], 'role', 'authenticated')::text, true);
    set local role authenticated; perform public.join_group(code); reset role;
  end loop;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u[4], 'role', 'authenticated')::text, true);
  set local role authenticated;
  gb := (public.create_group('Cross test B', null, 'Asia/Kolkata', t0, t0 + interval '48 hours', '{"round_count":2,"round_hours":24,"requires_approval":false}', true)->>'group_id')::uuid;
  reset role;
  perform set_config('app.now', t0::text, true);
  perform public.engine_tick_group(ga);
  select a.* into rec from public.assignments a join public.rounds r on r.id = a.round_id where a.group_id = ga and r.round_no = 1 limit 1;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', rec.giver_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  tid := public.create_task(ga, 'Draw a snowman', 'Draw it and send a photo', 'Drawing', 'text', null, false);
  conv := (public.get_round_view(ga, null)->'as_chris'->>'conversation_id')::uuid;
  reset role;
  attempts := array[
    format('select public.get_round_view(%L, null)', ga), format('select public.get_leaderboard(%L)', ga),
    format('select public.get_conversations(%L)', ga), format('select public.admin_overview(%L)', ga),
    format('select public.list_reports(%L)', ga), format('select public.create_task(%L, %L, %L, %L, %L, null, false)', ga, 'x', 'y z', 'Drawing', 'text'),
    format('select public.respond_task(%L, true, null)', tid), format('select public.review_task(%L, true, null)', tid),
    format('select public.cancel_task(%L)', tid), format('select public.submit_guess(%L, %L)', rec.round_id, rec.giver_id),
    format('select public.send_message(%L, %L, %L)', conv, 'hi', gen_random_uuid()), format('select public.pause_game(%L)', ga),
    format('select public.end_game_early(%L)', ga), format('select public.remove_member(%L, %L)', ga, rec.receiver_id)];
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u[4], 'role', 'authenticated')::text, true);
  foreach q in array attempts loop
    begin
      set local role authenticated;
      execute q;
      reset role;
      allowed := allowed || q || '; ';
    exception when raise_exception then
      reset role;
      if sqlerrm in ('not_member','not_found','not_organizer','invalid_guess') then denied := denied + 1; else allowed := allowed || sqlerrm || '; '; end if;
    end;
  end loop;
  if (select status from public.groups where id = ga) <> 'active' then raise exception 'CROSS_FAIL group A changed'; end if;
  if denied <> array_length(attempts, 1) then raise exception 'CROSS_FAIL denied=%/% allowed: %', denied, array_length(attempts,1), allowed; end if;
  raise exception 'CROSS_OK denied=%/% group_a_unchanged=true (rolled back)', denied, array_length(attempts, 1);
end
$x$;
