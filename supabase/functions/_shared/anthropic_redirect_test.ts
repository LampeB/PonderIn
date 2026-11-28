import { handleGrammarExercises } from "../generate-grammar-exercises/handler.ts";
import { redirectFixture } from "./redirect_fixture.ts";

type Handler = (request: Request) => Response | Promise<Response>;
async function loadVocabAssistant(): Promise<Handler> {
  // Capture the production entrypoint without opening an HTTP listener.
  const serve = Object.getOwnPropertyDescriptor(Deno, "serve")!;
  let handler: Handler | undefined;
  Object.defineProperty(Deno, "serve", {
    configurable: true,
    value: (registered: Handler) => {
      handler = registered;
    },
  });
  try {
    await import("../vocab-assistant/index.ts");
  } finally {
    Object.defineProperty(Deno, "serve", serve);
  }
  if (!handler) throw new Error("Missing vocabulary assistant entrypoint");
  return handler;
}

const handleVocabAssistant = await loadVocabAssistant();
const request = (body: object) =>
  new Request("https://edge.invalid", {
    method: "POST",
    headers: { Authorization: "Bearer fixture-user-token" },
    body: JSON.stringify(body),
  });

for (
  const [label, handler, input, errorStatus] of [
    [
      "grammar",
      handleGrammarExercises,
      {
        target_rule: { title: "plural" },
        target_language: "en",
        words: [{ word: "fixture-word", category: "noun" }],
      },
      503,
    ],
    [
      "vocabulary",
      handleVocabAssistant,
      {
        mode: "translate",
        sourceLang: "fr",
        targetLang: "de",
        word: "fixture-word",
      },
      502,
    ],
  ] as const
) {
  Deno.test(`${label} assistant refuses to resend its Anthropic request to a redirect`, async () => {
    const environment = {
      SUPABASE_URL: "https://supabase.invalid",
      SUPABASE_ANON_KEY: "fixture-public",
      SUPABASE_SERVICE_ROLE_KEY: "fixture-server",
      ANTHROPIC_API_KEY: "fixture-provider",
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
    for (const [name, value] of Object.entries(environment)) {
      setEnv(name, value);
    }
    const originalFetch = globalThis.fetch;
    const calls: string[] = [];
    const redirect = redirectFixture(
      label === "grammar" ? 307 : 308,
      (url) =>
        url.origin === "https://api.anthropic.com" &&
        url.pathname === "/v1/messages",
      (input) => {
        const url = new URL(String(input));
        if (url.origin !== environment.SUPABASE_URL) {
          throw new Error("Unexpected request destination");
        }
        calls.push(url.pathname);
        if (url.pathname === "/auth/v1/user") {
          return Promise.resolve(Response.json({ id: "fixture-user" }));
        }
        return Promise.resolve(Response.json({ allowed: true }));
      },
    );
    globalThis.fetch = redirect.transport;
    try {
      if (handler === handleVocabAssistant) {
        for (
          const invalid of [{ sourceLang: "toString" }, {
            targetLang: "valueOf",
          }]
        ) {
          const response = await handler(request({ ...input, ...invalid }));
          if (response.status !== 400 || calls.length !== 0) {
            throw new Error("An inherited language reached Auth or quota");
          }
        }
      }
      const result = await handler(request(input));
      const sent = redirect.originalRequest();
      if (
        result.status !== errorStatus ||
        sent.headers.get("Authorization") !== "Bearer fixture-provider" ||
        !(await sent.text()).includes("fixture-word") ||
        calls.join() !== "/auth/v1/user,/rest/v1/rpc/consume_provider_quota"
      ) throw new Error("Unexpected redirect handling for Anthropic");
    } finally {
      globalThis.fetch = originalFetch;
      for (const [name, value] of previous) setEnv(name, value);
    }
  });
}
