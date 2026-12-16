// FCM HTTP v1 helpers. Pure Web APIs (fetch, crypto.subtle) so they run in Supabase Edge (Deno) and in Node 22 tests.
// The Firebase service account JSON is read from a function secret at runtime; it is never in the repo or the APK.

export interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
}

export interface PushItem {
  notification_id: string;
  title: string;
  body: string;
  route: string | null;
  kind: string;
}

const b64url = (data: ArrayBuffer | Uint8Array | string): string => {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data as ArrayBuffer);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

function pemToDer(pem: string): ArrayBuffer {
  const body = pem.replace(/-----BEGIN [^-]+-----/, "").replace(/-----END [^-]+-----/, "").replace(/\s+/g, "");
  const raw = atob(body);
  const out = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
  return out.buffer;
}

/** Signed JWT assertion for Google's OAuth token endpoint (RS256). */
export async function signAssertion(sa: ServiceAccount, nowSeconds: number): Promise<string> {
  const header = { alg: "RS256", typ: "JWT" };
  const claims = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: sa.token_uri ?? "https://oauth2.googleapis.com/token",
    iat: nowSeconds,
    exp: nowSeconds + 3600,
  };
  const unsigned = `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(claims))}`;
  const key = await crypto.subtle.importKey("pkcs8", pemToDer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  return `${unsigned}.${b64url(sig)}`;
}

export async function getAccessToken(sa: ServiceAccount, fetchFn: typeof fetch = fetch): Promise<string> {
  const assertion = await signAssertion(sa, Math.floor(Date.now() / 1000));
  const res = await fetchFn(sa.token_uri ?? "https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!res.ok) throw new Error(`oauth ${res.status}`);
  const json = await res.json();
  return json.access_token as string;
}

/** The exact message sent to a device. Only the queued generic text and a route: no ids of other people. */
export function buildMessage(token: string, item: PushItem) {
  return {
    message: {
      token,
      notification: { title: item.title, body: item.body },
      data: { route: item.route ?? "/", kind: item.kind, notification_id: item.notification_id },
      android: {
        priority: "high",
        notification: { channel_id: item.kind === "message" ? "chrisma_messages" : "chrisma_game", tag: item.kind },
      },
    },
  };
}

export type SendResult = "sent" | "invalid_token" | "retry";

export async function sendOne(projectId: string, accessToken: string, token: string, item: PushItem,
                              fetchFn: typeof fetch = fetch): Promise<SendResult> {
  const res = await fetchFn(`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`, {
    method: "POST",
    headers: { authorization: `Bearer ${accessToken}`, "content-type": "application/json" },
    body: JSON.stringify(buildMessage(token, item)),
  });
  if (res.ok) return "sent";
  if (res.status === 404 || res.status === 400) {
    const text = await res.text();
    if (text.includes("UNREGISTERED") || text.includes("INVALID_ARGUMENT")) return "invalid_token";
  }
  return "retry";
}
