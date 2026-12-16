-- CHRISMA CHRIS — hosted smoke test that leaves NO data behind.
-- Plays a complete 3-player, 2-round game (create → join → start → tasks → guesses → Grand Reveal) on the real
-- hosted schema, checks scores, privacy and idempotency, then ALWAYS raises at the end so the whole transaction
-- (fictional users included) is rolled back. Expected outcome: an error whose message starts with SMOKE_OK.
do $smoke$
declare
  u uuid[] := array[gen_random_uuid(), gen_random_uuid(), gen_random_uuid()];
  t0 timestamptz := date_trunc('hour', now()) + interval '2 hours';
  res jsonb; g uuid; code text; rec record; tid uuid; n int; board jsonb;
  expected jsonb := '{}'::jsonb; got jsonb; leaks int := 0; st text; started timestamptz := clock_timestamp();
begin
  update public.engine_config set allow_time_override = true;          -- rolled back with everything else
  perform set_config('app.now', (t0 - interval '1 hour')::text, true);
  for i in 1..3 loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (u[i], 'smoke-' || replace(u[i]::text, '-', '') || '@test.invalid',
            jsonb_build_object('display_name', 'Smoke Player ' || i));
    expected := expected || jsonb_build_object(u[i]::text, 0);
  end loop;

  -- organizer creates and publishes; two players join with the code
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u[1], 'role', 'authenticated')::text, true);
  set local role authenticated;
  res := public.create_group('Smoke test', 'rollback only', 'Asia/Kolkata', t0, t0 + interval '48 hours',
           '{"round_count":2,"round_hours":24,"requires_approval":false,"points_task":10,"points_guess":5,"guess_attempts":2}'::jsonb, true);
  reset role;
  g := (res->>'group_id')::uuid; code := res->>'invite_code';
  for i in 2..3 loop
    perform set_config('request.jwt.claims', jsonb_build_object('sub', u[i], 'role', 'authenticated')::text, true);
    set local role authenticated;
    perform public.join_group(code);
    reset role;
  end loop;

  -- start
  perform set_config('app.now', t0::text, true);
  perform public.engine_tick_group(g);

  for rn in 1..2 loop
    for rec in select a.id aid, a.round_id, a.giver_id, a.receiver_id, si.alias
                 from public.assignments a join public.rounds r on r.id = a.round_id
                 join public.secret_identities si on si.assignment_id = a.id
                where a.group_id = g and r.round_no = rn loop
      -- privacy: the receiver can read neither the assignment nor the alias mapping
      perform set_config('request.jwt.claims', jsonb_build_object('sub', rec.receiver_id, 'role', 'authenticated')::text, true);
      set local role authenticated;
      select count(*) into n from public.assignments where receiver_id = rec.receiver_id; leaks := leaks + n;
      select count(*) into n from public.secret_identities where alias = rec.alias;     leaks := leaks + n;
      reset role;
      -- giver sends a task, receiver accepts and submits, giver approves
      perform set_config('request.jwt.claims', jsonb_build_object('sub', rec.giver_id, 'role', 'authenticated')::text, true);
      set local role authenticated;
      tid := public.create_task(g, 'Smoke task r' || rn, 'Sing one line of a carol', 'Music', 'text', null, false);
      reset role;
      perform set_config('request.jwt.claims', jsonb_build_object('sub', rec.receiver_id, 'role', 'authenticated')::text, true);
      set local role authenticated;
      perform public.respond_task(tid, true, null);
      perform public.submit_task(tid, 'Done', '[]'::jsonb);
      perform public.submit_guess(rec.round_id, rec.giver_id);             -- correct guess, scored at the reveal
      reset role;
      perform set_config('request.jwt.claims', jsonb_build_object('sub', rec.giver_id, 'role', 'authenticated')::text, true);
      set local role authenticated;
      perform public.review_task(tid, true, 'Nice');
      reset role;
      expected := jsonb_set(expected, array[rec.receiver_id::text], to_jsonb((expected->>rec.receiver_id::text)::int + 15));
    end loop;
    perform set_config('app.now', (t0 + make_interval(hours => 24 * rn))::text, true);
    perform public.engine_tick_group(g);
  end loop;

  select status into st from public.groups where id = g;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', u[1], 'role', 'authenticated')::text, true);
  set local role authenticated;
  board := to_jsonb(public.get_leaderboard(g));
  reset role;
  select jsonb_object_agg(e->>'user_id', (e->>'points')::int) into got from jsonb_array_elements(board) e;

  if st <> 'revealed' then raise exception 'SMOKE_FAIL group status %', st; end if;
  if got is distinct from expected then raise exception 'SMOKE_FAIL scores % expected %', got, expected; end if;
  if leaks <> 0 then raise exception 'SMOKE_FAIL privacy leaks %', leaks; end if;
  if public.grand_reveal(g) then raise exception 'SMOKE_FAIL reveal not idempotent'; end if;

  raise exception 'SMOKE_OK status=% scores_match=true privacy_leaks=0 reveal_idempotent=true ms=% (rolled back)',
    st, round(extract(epoch from clock_timestamp() - started) * 1000);
end
$smoke$;
