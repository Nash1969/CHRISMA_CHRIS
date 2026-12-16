-- No client writes. A receipt preserves audit attribution and makes a lost response retryable.
create table private.deleted_groups (
  group_id uuid primary key,
  owner_id uuid not null,
  deleted_at timestamptz not null default now()
);
alter table private.deleted_groups enable row level security;
alter table private.deleted_groups force row level security;
revoke all on private.deleted_groups from public, anon, authenticated, service_role;

-- Keep the original audit events. Never keep a dangling live group reference.
alter table public.audit_logs add column deleted_group_id uuid references private.deleted_groups(group_id);
alter table public.audit_logs drop constraint audit_logs_group_id_fkey,
  add constraint audit_logs_group_id_fkey foreign key(group_id) references public.groups(id) on delete set null;
create index audit_deleted_group_idx on public.audit_logs(deleted_group_id) where deleted_group_id is not null;

-- The ledger remains immutable except inside the FK cascade of a receipted group deletion.
create or replace function public.ledger_append_only() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' and pg_trigger_depth() > 1
     and exists(select 1 from private.deleted_groups where group_id = old.group_id)
     and not exists(select 1 from public.groups where id = old.group_id) then
    return old;
  end if;
  raise exception 'points_ledger is append-only';
end $$;
revoke all on function public.ledger_append_only() from public, anon, authenticated;

create function public.delete_group(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare caller uuid := public.require_user(); owner_id uuid;
begin
  select organizer_id into owner_id from public.groups where id = p_group for update;
  if not found then
    if exists(select 1 from private.deleted_groups d where d.group_id = p_group and d.owner_id = caller) then
      return;
    end if;
    perform public.fail('not_organizer');
  end if;
  if owner_id is distinct from caller then perform public.fail('not_organizer'); end if;
  perform public.require_organizer(p_group);
  insert into private.deleted_groups(group_id,owner_id) values(p_group,caller);
  perform public.audit(p_group,'group_deleted');
  update public.audit_logs set deleted_group_id = p_group, group_id = null where group_id = p_group;
  -- group-owned rows, including scheduled jobs and notifications, cascade via their existing FKs.
  delete from public.groups where id = p_group;
end $$;
revoke all on function public.delete_group(uuid) from public, anon, authenticated, service_role;
grant execute on function public.delete_group(uuid) to authenticated;

-- The existing unique (round, guesser, attempt) is the idempotency key.
-- Serialize against concurrent submissions and deletion. Never return correctness.
create function public.submit_guess_once(p_round uuid, p_guessed_user uuid, p_attempt int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare caller uuid := public.require_user(); gid uuid; chosen uuid; allowed int; used int;
begin
  select g.id into gid from public.groups g join public.rounds r on r.group_id = g.id
    where r.id = p_round and public.is_group_member(g.id,caller) for update of g;
  if not found then perform public.fail('not_member'); end if;
  select guess_attempts into allowed from public.group_settings where group_id=gid;
  select guessed_user_id into chosen from public.guesses
    where round_id=p_round and guesser_id=caller and attempt_no=p_attempt;
  if found then
    if chosen is distinct from p_guessed_user then perform public.fail('no_guesses_left'); end if;
    return jsonb_build_object('attempt_no',p_attempt,'attempts_left',allowed-p_attempt);
  end if;
  select count(*) into used from public.guesses where round_id=p_round and guesser_id=caller;
  if p_attempt is distinct from used+1 then perform public.fail('invalid_guess'); end if;
  return public.submit_guess(p_round,p_guessed_user);
end $$;
revoke all on function public.submit_guess_once(uuid,uuid,int) from public, anon, authenticated, service_role;
grant execute on function public.submit_guess_once(uuid,uuid,int) to authenticated;

-- Storage deletes must go through the Storage API. Only the server worker may obtain paths.
-- Retain receipts so late uploads, including abandoned ones, are picked up on the next pass.
create function public.deleted_group_evidence() returns table(object_name text)
language sql stable security definer set search_path = '' as $$
  select o.name from storage.objects o join private.deleted_groups d
    on split_part(o.name,'/',1) = d.group_id::text
   where o.bucket_id = 'evidence' and strpos(o.name,'/') > 0
     and not exists(select 1 from public.groups g where g.id=d.group_id)
   order by o.created_at limit 100
$$;
revoke all on function public.deleted_group_evidence() from public, anon, authenticated, service_role;
grant execute on function public.deleted_group_evidence() to service_role;

-- Each scheduled request authorizes one batch. Clients cannot choose paths or mint tickets.
create table private.cleanup_ticket (
  singleton boolean primary key default true check (singleton),
  ticket uuid not null, expires_at timestamptz not null
);
alter table private.cleanup_ticket enable row level security;
alter table private.cleanup_ticket force row level security;
revoke all on private.cleanup_ticket from public, anon, authenticated, service_role;

create function public.take_deleted_group_evidence(p_ticket uuid) returns table(object_name text)
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.cleanup_ticket where ticket=p_ticket and expires_at>clock_timestamp();
  if not found then raise exception 'invalid_ticket'; end if;
  return query select e.object_name from public.deleted_group_evidence() e;
end $$;
revoke all on function public.take_deleted_group_evidence(uuid) from public, anon, authenticated, service_role;
grant execute on function public.take_deleted_group_evidence(uuid) to service_role;

create function private.dispatch_group_cleanup() returns void
language plpgsql security definer set search_path = '' as $$
declare nonce uuid:=gen_random_uuid();
begin
  if not exists(select from public.deleted_group_evidence()) then return; end if;
  insert into private.cleanup_ticket(ticket,expires_at) values(nonce,clock_timestamp()+interval '5 minutes')
    on conflict(singleton) do update set ticket=excluded.ticket, expires_at=excluded.expires_at;
  perform net.http_post(url:='https://jloqyxwakocmpkybxkjk.supabase.co/functions/v1/cleanup-deleted-groups',
    body:=jsonb_build_object('ticket',nonce),timeout_milliseconds:=30000);
end $$;
revoke all on function private.dispatch_group_cleanup() from public, anon, authenticated, service_role;

do $$
begin
  if exists(select from pg_extension where extname='pg_cron') then
    create extension if not exists pg_net with schema extensions;
    perform cron.schedule('chrisma-deleted-evidence','*/15 * * * *','select private.dispatch_group_cleanup()');
  end if;
end $$;
