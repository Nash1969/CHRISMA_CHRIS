-- Rollback-only: run on an isolated database after all migrations.
begin;
do $$
declare
  u uuid[]:=array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()];
  g uuid; other uuid; t timestamptz:=now()+interval '2 hours';
  r jsonb; a record; tid uuid; cid uuid; job text; tbl text; c int;
begin
  update public.engine_config set allow_time_override=true;
  for i in 1..4 loop
    insert into auth.users(id,raw_user_meta_data) values(u[i],jsonb_build_object('display_name','Test Player '||i));
  end loop;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u[4],'role','authenticated','is_anonymous',true)::text,true);
  set local role authenticated;
  other:=(public.create_group('Unrelated group',null,'Asia/Kolkata',t,t+interval '48 hours','{"round_count":2}'::jsonb,true)->>'group_id')::uuid;
  reset role;
  for pass in 1..2 loop
    perform set_config('app.now',(t-interval '1 hour')::text,true);
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'role','authenticated','is_anonymous',true)::text,true);
    set local role authenticated;
    r:=public.create_group('Delete test',null,'Asia/Kolkata',t,t+interval '48 hours',
      '{"round_count":2,"round_hours":24,"requires_approval":false,"guess_attempts":1}'::jsonb,true);
    g:=(r->>'group_id')::uuid;
    for i in 2..4 loop
      perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'role','authenticated','is_anonymous',true)::text,true);
      if i<4 then perform public.join_group(r->>'invite_code'); end if;
      begin
        perform public.delete_group(g);
        raise exception 'unauthorized delete allowed';
      exception when sqlstate 'P0001' then if sqlerrm<>'not_organizer' then raise; end if; end;
    end loop;
    reset role;
    perform set_config('app.now',t::text,true);
    perform public.engine_tick_group(g);
    select x.* into strict a from public.assignments x join public.rounds rr on rr.id=x.round_id
      where x.group_id=g and rr.round_no=1 limit 1;
    select id into cid from public.conversations where assignment_id=a.id;
    perform set_config('request.jwt.claims',jsonb_build_object('sub',a.giver_id,'role','authenticated')::text,true);
    set local role authenticated;
    tid:=public.create_task(g,'Task test','Sing one line','Music','text',null,false);
    perform public.send_message(cid,'Testing',gen_random_uuid());
    perform set_config('request.jwt.claims',jsonb_build_object('sub',a.receiver_id,'role','authenticated')::text,true);
    perform public.respond_task(tid,true,null);
    perform public.submit_task(tid,'Done','[]'::jsonb);
    r:=public.submit_guess_once(a.round_id,a.giver_id,1);
    if r<>public.submit_guess_once(a.round_id,a.giver_id,1) or r<>'{"attempt_no":1,"attempts_left":0}'::jsonb then raise exception 'retry mismatch'; end if;
    begin
      perform public.submit_guess_once(a.round_id,u[4],1);
      raise exception 'overwrote guess';
    exception when sqlstate 'P0001' then if sqlerrm<>'no_guesses_left' then raise; end if; end;
    if public.get_round_view(g,null)#>>'{as_child,guess,is_correct}' is not null then raise exception 'guess leaked'; end if;
    perform set_config('request.jwt.claims',jsonb_build_object('sub',a.giver_id,'role','authenticated')::text,true);
    perform public.review_task(tid,true,'Nice');
    reset role;
    if pass=2 then
      perform set_config('app.now',(t+interval '24 hours')::text,true); perform public.engine_tick_group(g);
      perform set_config('app.now',(t+interval '48 hours')::text,true); perform public.engine_tick_group(g);
    end if;
    if (select status from public.groups where id=g) is distinct from (case when pass=1 then 'active' else 'revealed' end) then raise exception 'wrong phase'; end if;
    if not exists(select from public.points_ledger where group_id=g) then raise exception 'no ledger'; end if;
    begin
      delete from public.points_ledger where group_id=g;
      raise exception 'ledger unprotected';
    exception when sqlstate 'P0001' then if sqlerrm<>'points_ledger is append-only' then raise; end if; end;
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'role','authenticated','is_anonymous',true)::text,true);
    set local role authenticated;
    perform public.delete_group(g); perform public.delete_group(g);
    reset role;
    for tbl in select table_name from information_schema.columns where table_schema='public' and column_name='group_id' loop
      execute format('select count(*) from public.%I where group_id=$1',tbl) into c using g;
      if c<>0 then raise exception 'leftovers %',tbl; end if;
    end loop;
    if exists(select from public.groups where id=g) or not exists(select from public.groups where id=other)
       or (select count(*) from public.profiles where id=any(u))<>4
       or not exists(select from public.audit_logs where deleted_group_id=g and action='group_deleted')
       or exists(select from public.messages where conversation_id=cid)
       or exists(select from public.task_submissions where task_id=tid) then raise exception 'cascade failure'; end if;
  end loop;
  -- The unrelated control group still has only its owner and has never started.
  if (select status from public.groups where id=other) is distinct from 'scheduled'
    then raise exception 'expected scheduled group'; end if;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u[4],'role','authenticated','is_anonymous',true)::text,true);
  set local role authenticated;
  perform public.delete_group(other);
  reset role;
  if exists(select from public.groups where id=other) or exists(select from public.group_members where group_id=other)
    or not exists(select from public.profiles where id=u[4]) then raise exception 'scheduled deletion failed'; end if;
  if has_function_privilege('anon','public.delete_group(uuid)','execute')
    or has_function_privilege('authenticated','public.deleted_group_evidence()','execute') then raise exception 'unexpected grant'; end if;
end $$;
rollback;
