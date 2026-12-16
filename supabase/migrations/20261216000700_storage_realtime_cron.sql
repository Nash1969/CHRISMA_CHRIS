-- CHRISMA CHRIS · 0700 · Storage buckets & policies, Realtime publication, pg_cron schedule, push queue.

-- Storage (private buckets; the app reads files through short-lived signed URLs).
-- evidence: <group_id>/<task_id>/<file>   avatars: <user_id>/<file>
create or replace function public.storage_can_upload_evidence(p_name text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare parts text[] := string_to_array(p_name, '/');
begin
  if array_length(parts, 1) <> 3 then return false; end if;
  return exists (select 1 from public.tasks t join public.groups g on g.id = t.group_id
                  where t.id::text = parts[2] and t.group_id::text = parts[1] and t.receiver_id = auth.uid()
                    and t.status in ('accepted','rejected') and g.status = 'active');
exception when others then return false;
end $$;

create or replace function public.storage_can_read_evidence(p_name text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare parts text[] := string_to_array(p_name, '/');
begin
  if array_length(parts, 1) <> 3 then return false; end if;
  return exists (select 1 from public.tasks t where t.id::text = parts[2] and t.group_id::text = parts[1] and public.rls_task_party(t.id));
exception when others then return false;
end $$;

create or replace function public.storage_can_read_avatar(p_name text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare parts text[] := string_to_array(p_name, '/');
begin
  if array_length(parts, 1) <> 2 then return false; end if;
  return parts[1] = auth.uid()::text or public.rls_shares_group(parts[1]::uuid);
exception when others then return false;
end $$;

do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'storage' and table_name = 'buckets') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('evidence', 'evidence', false, 20971520, array['image/jpeg','image/png','image/webp','image/heic','video/mp4','video/quicktime','audio/mp4','audio/aac','audio/mpeg','audio/ogg','audio/webm']),
           ('avatars', 'avatars', false, 2097152, array['image/jpeg','image/png','image/webp'])
    on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

    execute $p$create policy evidence_insert on storage.objects for insert to authenticated
      with check (bucket_id = 'evidence' and public.storage_can_upload_evidence(name))$p$;
    execute $p$create policy evidence_read on storage.objects for select to authenticated
      using (bucket_id = 'evidence' and public.storage_can_read_evidence(name))$p$;
    execute $p$create policy avatars_insert on storage.objects for insert to authenticated
      with check (bucket_id = 'avatars' and split_part(name, '/', 1) = auth.uid()::text)$p$;
    execute $p$create policy avatars_update on storage.objects for update to authenticated
      using (bucket_id = 'avatars' and split_part(name, '/', 1) = auth.uid()::text)$p$;
    execute $p$create policy avatars_delete on storage.objects for delete to authenticated
      using (bucket_id = 'avatars' and split_part(name, '/', 1) = auth.uid()::text)$p$;
    execute $p$create policy avatars_read on storage.objects for select to authenticated
      using (bucket_id = 'avatars' and public.storage_can_read_avatar(name))$p$;
  end if;
end $$;

-- Realtime: clients subscribe to these with their own JWT; the SELECT policies above decide what they receive.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.messages, public.notifications, public.tasks, public.rounds, public.groups;
  end if;
end $$;

-- Push queue: the send-push Edge Function (service role) claims a batch, sends via FCM, then completes each item.
create or replace function public.claim_push_batch(p_limit int default 100) returns table (
  notification_id uuid, user_id uuid, title text, body text, route text, kind text, tokens text[])
language plpgsql security definer set search_path = '' as $$
begin
  return query
  with c as (
    select n.id from public.notifications n
     where (n.push_status = 'pending' or (n.push_status = 'failed' and n.push_attempts < 3))
       and n.created_at > now() - interval '1 day'
     order by n.created_at limit p_limit for update skip locked)
  update public.notifications n set push_status = 'sending', push_attempts = n.push_attempts + 1
    from c where n.id = c.id
  returning n.id, n.user_id, n.title, n.body, n.route, n.kind,
            (select coalesce(array_agg(d.token), '{}') from public.device_tokens d where d.user_id = n.user_id);
end $$;

create or replace function public.complete_push(p_notification uuid, p_status text, p_invalid_tokens text[] default '{}') returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_status not in ('sent','failed','skipped') then raise exception 'bad status'; end if;
  update public.notifications set push_status = p_status where id = p_notification;
  delete from public.device_tokens where token = any (coalesce(p_invalid_tokens, '{}'));
end $$;

-- Scheduler (pg_cron). Re-runnable: unschedules an existing job with the same name first.
do $$
begin
  -- pg_cron lives in one database (cron.database_name, 'postgres' on Supabase); other databases (local test copies) skip it.
  if exists (select 1 from pg_available_extensions where name = 'pg_cron')
     and coalesce(current_setting('cron.database_name', true), 'postgres') = current_database() then
    create extension if not exists pg_cron;
    perform cron.unschedule(jobid) from cron.job where jobname = 'chrisma-engine-tick';
    perform cron.schedule('chrisma-engine-tick', '* * * * *', 'select public.engine_tick()');
    perform cron.unschedule(jobid) from cron.job where jobname = 'chrisma-housekeeping';
    perform cron.schedule('chrisma-housekeeping', '17 3 * * *',
      $c$delete from public.notifications where created_at < now() - interval '90 days';
         delete from public.scheduled_jobs where ran_at < now() - interval '30 days';
         delete from public.device_tokens where updated_at < now() - interval '120 days'$c$);
  end if;
end $$;
