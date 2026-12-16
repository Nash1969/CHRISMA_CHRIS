import { createClient } from "npm:@supabase/supabase-js@2";

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response(null, { status: 405 });
  const ticket = (await req.json().catch(() => null))?.ticket;
  if (typeof ticket !== "string" || !/^[0-9a-f-]{36}$/.test(ticket)) {
    return new Response(null, { status: 403 });
  }
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await admin.rpc("take_deleted_group_evidence", { p_ticket: ticket });
  if (error) return new Response(null, { status: error.message === "invalid_ticket" ? 403 : 503 });
  const paths = data.map((row: { object_name: string }) => row.object_name);
  if (!paths.length) return Response.json({ removed: 0 });
  const result = await admin.storage.from("evidence").remove(paths);
  if (result.error) return new Response(null, { status: 503 });
  return Response.json({ removed: result.data.length });
});
