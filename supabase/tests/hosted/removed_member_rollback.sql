-- CHRISMA CHRIS — hosted check of the removed-participant rules (D-11). Leaves NO data (always ends with an exception).
-- 4 fictional players; round 1 closes, round 2 runs, the organizer removes one player. Expected: REMOVAL_OK 6/6.
do $r$
declare
  u uuid[] := array[gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid()];
  t0 timestamptz := date_trunc('hour', now()) + interval '2 hours';
  g uuid; code text; v uuid; r2 uuid; n int; ok int := 0; rec record; conv uuid;
begin
  update public.engine_config set allow_time_override = true;
  perform set_config('app.now', (t0 - interval '1 hour')::text, true);
  for i in 1..4 loop
    insert into auth.users (id, email, raw_user_meta_data) values (u[i], 'rm-' || replace(u[i]::text,'-','') || '@test.invalid', jsonb_build_object('display_name', 'Removal Player ' || i));
  end loop;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u[1], 'role', 'authenticated')::text, true);
  set local role authenticated;
  g := (public.create_group('Removal test', null, 'Asia/Kolkata', t0, t0 + interval '72 hours', '{"round_count":3,"round_hours":24,"requires_approval":false}', true)->>'group_id')::uuid;
  reset role;
  select gi.code into code from public.group_invitations gi where gi.group_id = g limit 1;
  for i in 2..4 loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub', u[i], 'role', 'authenticated')::text, true);
    set local role authenticated; perform public.join_group(code); reset role;
  end loop;
  perform set_config('app.now', t0::text, true); perform public.engine_tick_group(g);
  perform set_config('app.now', (t0 + interval '24 hours')::text, true); perform public.engine_tick_group(g);
  select id into r2 from public.rounds where group_id = g and round_no = 2;
  v := u[2];
  select a.* into rec from public.assignments a where a.round_id = r2 and a.giver_id = v;
  select id into conv from public.conversations where assignment_id = rec.id;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u[1], 'role', 'authenticated')::text, true);
  set local role authenticated; perform public.remove_member(g, v); reset role;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.assignments where round_id = r2; if n = 0 then ok := ok + 1; end if;
  select count(*) into n from public.secret_identities where assignment_id = rec.id; if n = 0 then ok := ok + 1; end if;
  select count(*) into n from public.conversations where id = conv; if n = 0 then ok := ok + 1; end if;
  select count(*) into n from public.round_members rm join public.rounds r on r.id = rm.round_id where r.group_id = g and r.round_no = 3; if n = 0 then ok := ok + 1; end if;
  begin
    perform public.get_round_view(g, r2);
  exception when raise_exception then if sqlerrm = 'round_not_available' then ok := ok + 1; end if; end;
  if (public.get_round_view(g, null)->'round'->>'round_no')::int = 1 then ok := ok + 1; end if;
  reset role;
  if ok <> 6 then raise exception 'REMOVAL_FAIL checks passed %/6', ok; end if;
  raise exception 'REMOVAL_OK 6/6 (current pairing, alias, chat, future players hidden; running round refused; history opens round 1) rolled back';
end
$r$;
