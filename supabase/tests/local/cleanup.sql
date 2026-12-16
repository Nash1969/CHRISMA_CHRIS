-- Local stub only. Hosted Storage writes always go through the API.
begin;
do $$
declare g uuid:=gen_random_uuid(); n uuid:=gen_random_uuid();
begin
  insert into private.deleted_groups values(g,gen_random_uuid(),now());
  insert into storage.objects(bucket_id,name) values('evidence',g||'/test'),('evidence',g||'0/other');
  insert into private.cleanup_ticket(ticket,expires_at) values(n,now()+interval '1 minute');
  if (select array_agg(object_name) from public.take_deleted_group_evidence(n)) is distinct from array[g||'/test'] then raise exception 'wrong batch'; end if;
  begin
    perform public.take_deleted_group_evidence(n);
    raise exception 'replay';
  exception when others then if sqlerrm<>'invalid_ticket' then raise; end if; end;
  if has_function_privilege('authenticated','public.take_deleted_group_evidence(uuid)','execute') then raise exception 'client access'; end if;
end $$;
rollback;
