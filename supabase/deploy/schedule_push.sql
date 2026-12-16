-- CHRISMA CHRIS · deploy-time only (NOT a migration): schedule the send-push Edge Function every minute.
-- Prerequisites on the Supabase project:
--   1. Extensions pg_cron and pg_net enabled (Dashboard > Database > Extensions).
--   2. Two Vault secrets created in the SQL editor (values never go into git):
--        select vault.create_secret('https://<project-ref>.supabase.co', 'project_url');
--        select vault.create_secret('<the same random string you set as PUSH_DISPATCH_SECRET>', 'push_dispatch_secret');
--   3. Edge Function deployed:  supabase functions deploy send-push --no-verify-jwt
--      and its secrets set:      supabase secrets set PUSH_DISPATCH_SECRET=... FIREBASE_SERVICE_ACCOUNT="$(cat service-account.json)"
select cron.unschedule(jobid) from cron.job where jobname = 'chrisma-send-push';
select cron.schedule(
  'chrisma-send-push',
  '* * * * *',
  $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/send-push',
    headers := jsonb_build_object(
      'content-type', 'application/json',
      'x-dispatch-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'push_dispatch_secret')),
    body := '{}'::jsonb,
    timeout_milliseconds := 20000)
  $$
);
