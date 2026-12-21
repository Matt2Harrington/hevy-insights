// Token broker for the Hevy OAuth flow, as a Cloudflare Worker.
//
// Hevy's token endpoint needs the app's client secret, and the secret may not ship in the
// iOS app or the repo. This worker holds it and does the two calls that need it. It stores
// nothing and logs nothing about tokens.
//
//   GET  /oauth/callback   Hevy redirects here; we pass code and state on to the app.
//   POST /token            { "code": "…" }           -> Hevy token response
//   POST /refresh          { "refresh_token": "…" }  -> Hevy token response
//
// Secrets (set with `wrangler secret put`): HEVY_CLIENT_ID, HEVY_CLIENT_SECRET.
// Vars (wrangler.toml): APP_CALLBACK_SCHEME.

const HEVY_TOKEN_URL = "https://hevy.com/api/token";
const MAX_FIELD_LENGTH = 4096;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/oauth/callback") {
      return relayCallback(url, env);
    }
    if (request.method === "POST" && url.pathname === "/token") {
      return forward(request, env, "authorization_code", "code");
    }
    if (request.method === "POST" && url.pathname === "/refresh") {
      return forward(request, env, "refresh_token", "refresh_token");
    }
    return json({ error: "not_found" }, 404);
  },
};

// Hevy sends the user's browser here. Hand the one-time code to the app through its URL
// scheme. Only the three known parameters are passed on.
function relayCallback(url, env) {
  const target = new URL(`${env.APP_CALLBACK_SCHEME}://oauth/callback`);
  for (const name of ["code", "state", "error"]) {
    const value = url.searchParams.get(name);
    if (value !== null && value.length <= MAX_FIELD_LENGTH) {
      target.searchParams.set(name, value);
    }
  }
  return new Response(null, {
    status: 302,
    headers: { Location: target.toString(), "Cache-Control": "no-store" },
  });
}

// Add the client credentials and pass the request to Hevy. The response goes back unchanged.
async function forward(request, env, grantType, field) {
  let body;
  try {
    body = await request.json();
  } catch {
    return json({ error: "invalid_request" }, 400);
  }
  const value = body?.[field];
  if (typeof value !== "string" || value.length === 0 || value.length > MAX_FIELD_LENGTH) {
    return json({ error: "invalid_request" }, 400);
  }

  const form = new URLSearchParams({
    grant_type: grantType,
    [field]: value,
    client_id: env.HEVY_CLIENT_ID,
    client_secret: env.HEVY_CLIENT_SECRET,
  });

  let upstream;
  try {
    upstream = await fetch(HEVY_TOKEN_URL, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form,
    });
  } catch {
    return json({ error: "upstream_unreachable" }, 502);
  }

  return new Response(await upstream.text(), {
    status: upstream.status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

function json(payload, status) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
