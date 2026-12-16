-- pgTAP structural checks. Run: psql -d <db> -f supabase/tests/pgtap/001_structure.sql
begin;
create extension if not exists pgtap schema extensions;   -- keep pgTAP's own objects out of public
set local search_path = public, extensions;
select plan(43);

select has_table('public', t, t || ' exists') from unnest(array['profiles','groups','group_settings','group_members','group_invitations',
  'join_requests','rounds','round_members','assignments','secret_identities','tasks','task_submissions','task_evidence','conversations',
  'conversation_members','messages','guesses','identity_reveals','points_ledger','achievement_definitions','user_achievements',
  'notifications','reports','device_tokens','audit_logs','scheduled_jobs']) t;

select ok((select bool_and(relrowsecurity and relforcerowsecurity) from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind = 'r'), 'RLS enabled and forced on every public table');
select ok(not exists (select 1 from information_schema.role_table_grants where table_schema = 'public' and grantee = 'anon'), 'anon has no table grants');
select ok(not exists (select 1 from information_schema.role_table_grants where table_schema = 'public' and grantee = 'authenticated'
                      and privilege_type in ('INSERT','DELETE','TRUNCATE')), 'authenticated cannot insert or delete directly');
select ok(not exists (select 1 from information_schema.role_table_grants where table_schema = 'public' and grantee = 'authenticated'
                      and table_name in ('message_authors','scheduled_jobs','engine_config','alias_words')), 'private tables have no client grants');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and p.prosecdef
                        and not exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%')),
          'every SECURITY DEFINER function pins search_path');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and p.proname ~ '^(rls_|storage_can_)'),
          'policy helpers are not exposed through the REST API schema');
select ok(not has_function_privilege('authenticated', 'public.grand_reveal(uuid)', 'execute'), 'clients cannot run the reveal');
select ok(not has_function_privilege('authenticated', 'public.engine_tick()', 'execute'), 'clients cannot run the scheduler');
select ok(has_function_privilege('authenticated', 'public.get_round_view(uuid, uuid)', 'execute'), 'clients can read their round view');
select col_is_unique('public', 'points_ledger', array['source_type','source_id','user_id'], 'ledger is idempotent per source');
select col_is_unique('public', 'secret_identities', array['group_id','alias'], 'aliases unique per game');
select has_trigger('public', 'points_ledger', 'points_ledger_no_update', 'ledger is append-only');
select ok(not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'tasks' and column_name = 'giver_id'),
          'tasks never store the giver');
select ok(not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'notifications' and column_name like '%alias%'),
          'notifications have no alias field');
select is((select count(*)::int from public.alias_words), 100, '50 adjectives + 50 nouns');
select is((select count(*)::int from public.achievement_definitions), 6, 'six achievements from the design');
select ok((select allow_time_override from public.engine_config) = false or current_database() = 'chrisma_test',
          'time override is off outside the test database');
select * from finish();
rollback;
