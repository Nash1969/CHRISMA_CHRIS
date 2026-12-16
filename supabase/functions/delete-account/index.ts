// delete-account: called by the signed-in user from Settings > Delete account.
// The caller is verified in code with auth.getUser (works with legacy and new JWT signing keys); the gateway check is off.
// 1. Anonymises the profile through the user's own RPC (name, avatar, devices removed; organizer of an open game is refused).
// 2. If the user never played, the login and profile are deleted outright.
//    If they appear in other players' game history, the login is scrubbed (email replaced, metadata cleared, banned)
//    so no personal data remains while other people's results stay intact.
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, content-type, apikey" };

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return new Response("method not allowed", { status: 405, headers: cors });
  const auth = req.headers.get("authorization") ?? "";
  const jwt = auth.replace(/^Bearer\s+/i, "");
  if (!jwt) return Response.json({ error: "not_authenticated" }, { status: 401, headers: cors });
  const url = Deno.env.get("SUPABASE_URL")!;
  const asUser = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { authorization: `Bearer ${jwt}` } }, auth: { persistSession: false },
  });
  const { data: { user }, error: userErr } = await asUser.auth.getUser(jwt);
  if (userErr || !user) return Response.json({ error: "not_authenticated" }, { status: 401, headers: cors });

  const { error: anonErr } = await asUser.rpc("anonymise_my_account");
  if (anonErr) return Response.json({ error: anonErr.message }, { status: 409, headers: cors });

  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const { count } = await admin.from("group_members").select("group_id", { count: "exact", head: true }).eq("user_id", user.id);
  if (!count) {
    await admin.from("profiles").delete().eq("id", user.id);
    const { error } = await admin.auth.admin.deleteUser(user.id);
    if (error) return Response.json({ error: error.message }, { status: 500, headers: cors });
    return Response.json({ deleted: true, mode: "removed" }, { headers: cors });
  }
  const { error } = await admin.auth.admin.updateUserById(user.id, {
    email: `deleted-${user.id}@users.invalid`, user_metadata: {}, ban_duration: "876000h",
  });
  if (error) return Response.json({ error: error.message }, { status: 500, headers: cors });
  return Response.json({ deleted: true, mode: "scrubbed" }, { headers: cors });
});
