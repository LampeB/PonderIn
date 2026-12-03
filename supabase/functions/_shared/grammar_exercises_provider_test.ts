// Layer SF — generate-grammar-exercises with a fake AI provider.
import { handleGrammarExercises } from "../generate-grammar-exercises/handler.ts";

for (const apiKey of [undefined, "fixture-provider-key"]) {
  Deno.test(
    apiKey
      ? "grammar exercises return a stable error for an Anthropic rejection"
      : "grammar exercises return a stable error when the provider key is absent",
    async () => {
      const environment = {
        SUPABASE_URL: "https://supabase.invalid",
        SUPABASE_ANON_KEY: "fixture-public",
        SUPABASE_SERVICE_ROLE_KEY: "fixture-server",
        ANTHROPIC_API_KEY: apiKey,
        ANTHROPIC_AUTH_TOKEN: undefined,
        ANTHROPIC_BASE_URL: undefined,
      };
      const previous = Object.keys(environment).map((name) =>
        [name, Deno.env.get(name)] as const
      );
      const setEnv = (name: string, value: string | undefined) => {
        if (value === undefined) Deno.env.delete(name);
        else Deno.env.set(name, value);
      };
      const realFetch = globalThis.fetch;
      let permits = 0;
      const providerCalls: Array<string | null> = [];
      for (const [name, value] of Object.entries(environment)) {
        setEnv(name, value);
      }
      globalThis.fetch = (target, init) => {
        const request = new Request(target, init);
        const { hostname, pathname } = new URL(request.url);
        if (hostname === "supabase.invalid" && pathname === "/auth/v1/user") {
          return Promise.resolve(Response.json({ id: "fixture-user" }));
        }
        if (
          hostname === "supabase.invalid" &&
          pathname === "/rest/v1/rpc/consume_provider_quota"
        ) {
          permits++;
          return Promise.resolve(Response.json({ allowed: true }));
        }
        if (hostname === "api.anthropic.com" && pathname === "/v1/messages") {
          providerCalls.push(request.headers.get("Authorization"));
          return Promise.resolve(Response.json({
            error: {
              type: "permission_error",
              message: "private upstream restriction",
            },
          }, { status: 403 }));
        }
        throw new Error(`Unexpected test request: ${request.url}`);
      };
      try {
        const response = await handleGrammarExercises(
          new Request("https://edge.invalid", {
            method: "POST",
            headers: { Authorization: "Bearer fixture-user-token" },
            body: JSON.stringify({
              target_rule: { title: "plural" },
              target_language: "en",
              words: [{ word: "apple", category: "noun" }],
            }),
          }),
        );
        if (
          response.status !== 503 ||
          await response.text() !== '{"error":"service_unavailable"}'
        ) throw new Error("Grammar returned an unstable provider failure");
        if (
          permits !== 1 || JSON.stringify(providerCalls) !==
            JSON.stringify(apiKey ? [`Bearer ${apiKey}`] : [])
        ) {
          throw new Error(
            "Expected the real SDK to enforce provider credentials",
          );
        }
      } finally {
        globalThis.fetch = realFetch;
        for (const [name, value] of previous) setEnv(name, value);
      }
    },
  );
}
