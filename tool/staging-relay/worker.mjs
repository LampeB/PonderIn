// Cloudflare Worker "staging": relays every request, WebSocket upgrades
// included, to the Supabase project named by the SUPABASE_URL variable.
// The recette build talks to https://staging.<account>.workers.dev so that
// the address itself says which environment it is.
// Deployment and rollback: docs/runbooks/recette-staging.md.
export default {
  async fetch(request, env) {
    if (!env.SUPABASE_URL) {
      return new Response('SUPABASE_URL is not set on this Worker', { status: 503 });
    }
    const target = new URL(env.SUPABASE_URL);
    if (target.protocol !== 'https:') {
      return new Response('SUPABASE_URL must be an https URL', { status: 503 });
    }
    const url = new URL(request.url);
    url.protocol = target.protocol;
    url.host = target.host;
    return fetch(new Request(url, request), { redirect: 'manual' });
  },
};
