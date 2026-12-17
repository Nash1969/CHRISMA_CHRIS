-- Isolated anonymous callers, all changes rolled back.
begin;
do $$
declare
  u uuid[]:='{}'; g uuid; r jsonb; v_code text; req uuid; first_id uuid; later uuid;
  t timestamptz:=now()+interval '2 hours'; before_draw jsonb; before_alias jsonb; future_chat uuid;
begin
  update public.engine_config set allow_time_override=true;
  for i in 1..7 loop
    u:=array_append(u,gen_random_uuid());
    insert into auth.users(id,raw_user_meta_data) values(u[i],jsonb_build_object('display_name','Test Player '||i));
  end loop;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'role','authenticated','is_anonymous',true)::text,true);
  set local role authenticated;
  r:=public.create_group('Late admission',null,'Asia/Kolkata',t,t+interval '96 hours',
    '{"round_count":3,"round_hours":24,"requires_approval":false}'::jsonb,true);
  g:=(r->>'group_id')::uuid; v_code:=r->>'invite_code';
  for i in 2..4 loop
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'role','authenticated','is_anonymous',true)::text,true);
    perform public.join_group(v_code);
  end loop;
  reset role;
  perform set_config('app.now',t::text,true);
  perform public.engine_tick_group(g);
  select id into strict first_id from public.rounds where group_id=g and round_no=1;
  select id into strict later from public.rounds where group_id=g and round_no=2;
  insert into public.points_ledger(group_id,user_id,points,reason,source_type,source_id)
    values(g,u[1],10,'adjustment','admin',gen_random_uuid());
  select c.id into strict future_chat from public.conversations c join public.assignments a on c.assignment_id=a.id
    where a.round_id=later and a.giver_id=u[4];
  select jsonb_agg(a order by id) into before_draw from public.assignments a where round_id=first_id;
  select jsonb_agg(a order by id) into before_alias from public.secret_identities a where group_id=g;
  set local role authenticated;
  begin
    perform public.send_message(future_chat,'blocked');
    raise exception 'future chat writable';
  exception when sqlstate 'P0001' then if sqlerrm<>'chat_closed' then raise; end if; end;
  if public.get_round_view(g,later)->>'as_chris' is not null or exists(select from public.assignments where round_id=later)
    or jsonb_array_length(public.get_conversations(g))<>3 then raise exception 'future leak'; end if;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'role','authenticated')::text,true);
  v_code:=public.create_invitation(g);
  for i in 5..6 loop
    if i=6 then perform public.pause_game(g); end if;
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'role','authenticated','is_anonymous',true)::text,true);
    if public.preview_invitation(v_code)->>'requires_approval'<>'true' or public.join_group(v_code)->>'status'<>'pending'
      then raise exception 'auto admitted'; end if;
    perform public.join_group(v_code);
    reset role;
    select id into strict req from public.join_requests where group_id=g and user_id=u[i];
    set local role authenticated;
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[3],'role','authenticated')::text,true);
    begin
      perform public.decide_join_request(req,true);
      raise exception 'non-owner approved';
    exception when sqlstate 'P0001' then if sqlerrm<>'not_organizer' then raise; end if; end;
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'role','authenticated')::text,true);
    perform public.decide_join_request(req,true);
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'role','authenticated')::text,true);
    if public.join_group(v_code)->>'status'<>'reserved' or exists(select from public.groups where id=g)
      or exists(select from public.assignments where group_id=g) or exists(select from public.secret_identities where group_id=g)
      then raise exception 'premature access'; end if;
    perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'role','authenticated')::text,true);
    if i=6 then perform public.resume_game(g); end if;
  end loop;
  reset role;
  if (select sum(points) from public.points_ledger where group_id=g and user_id=u[1]) is distinct from 10
     or before_draw is distinct from (select jsonb_agg(a order by id) from public.assignments a where round_id=first_id)
     or not (select jsonb_agg(a order by id) from public.secret_identities a where group_id=g) @> before_alias
     or (select uses from public.group_invitations where code=v_code)<>2
     or (select count(*) from public.group_members where group_id=g)<>4 then raise exception 'changed history or duplicate admission'; end if;
  for step in 1..2 loop
    perform set_config('app.now',(t+step*interval '24 hours'+interval '1 minute')::text,true);
    perform public.engine_tick_group(g);
    if (select count(*) from public.group_members where group_id=g and status='active')<>6
       or (select count(*) from public.assignments a join public.rounds rd on rd.id=a.round_id where a.group_id=g and rd.status='active')<>6
       then raise exception 'activation failed'; end if;
    for i in 5..6 loop
      perform set_config('request.jwt.claims',jsonb_build_object('sub',u[i],'role','authenticated','is_anonymous',true)::text,true);
      set local role authenticated;
      r:=public.get_round_view(g);
      if r->>'as_chris' is null or r->'as_child'->>'chris' is not null or r->>'my_points'<>'0'
        or (select count(*) from public.assignments where group_id=g)<>step then raise exception 'pair or privacy failed'; end if;
      reset role;
    end loop;
  end loop;
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u[1],'role','authenticated')::text,true);
  set local role authenticated;
  begin
    perform public.create_invitation(g);
    raise exception 'final round invited';
  exception when sqlstate 'P0001' then if sqlerrm<>'game_started' then raise; end if; end;
  reset role;
end $$;
rollback;
