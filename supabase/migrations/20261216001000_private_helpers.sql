-- CHRISMA CHRIS — move RLS / Storage policy helpers out of the exposed API schema.
--
-- The rls_* and storage_can_* SECURITY DEFINER helpers exist only to be called from row-level-security and
-- storage policies. In `public` they were also reachable as /rest/v1/rpc/<name> (Supabase advisor 0029).
-- Policies bind functions by OID, so moving them keeps every policy intact. The schema `private` is not exposed
-- by PostgREST. `authenticated` keeps USAGE + EXECUTE because policies run as the querying role.

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

do $$
declare
  f record;
begin
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and (p.proname like 'rls\_%' or p.proname like 'storage\_can\_%')
  loop
    execute format('alter function %s set schema private', f.sig);
  end loop;
end $$;

-- Helper bodies use search_path = '' and fully qualified names; re-point calls between helpers to `private`.
do $$
declare
  f record;
  def text;
begin
  for f in
    select p.oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and (p.prosrc ~ 'public\.rls_' or p.prosrc ~ 'public\.storage_can_')
  loop
    def := pg_get_functiondef(f.oid);
    def := regexp_replace(def, 'public\.(rls_|storage_can_)', 'private.\1', 'g');
    execute def;
  end loop;
end $$;

-- No helper may be callable by anon, and nothing else in `private` is granted by default.
revoke execute on all functions in schema private from public, anon;
grant execute on all functions in schema private to authenticated, service_role;
alter default privileges in schema private revoke execute on functions from public;
