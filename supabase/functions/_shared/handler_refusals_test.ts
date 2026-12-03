// Layer SF — each deployable Edge function refuses a caller without a valid
// credential at its own handler, before any quota, provider or storage call.
import { handleAudioProvision } from "../audio-provision/handler.ts";
import { handleRetiredTts } from "../elevenlabs-proxy/handler.ts";
import { handleTranscription as handleElevenLabsStt } from "../elevenlabs-stt-proxy/handler.ts";
import { handleGrammarExercises } from "../generate-grammar-exercises/handler.ts";
import { handleSeedAudioPublish } from "../seed-audio-publish/handler.ts";
import { handleVocabAssistant } from "../vocab-assistant/handler.ts";
import { handleTranscription as handleWhisper } from "../whisper-proxy/handler.ts";
import deployable from "../deployable-functions.json" with { type: "json" };

type Handler = (request: Request) => Response | Promise<Response>;

const projectUrl = "https://supabase.invalid";
// Mono 16 kHz PCM16 WAVE containing one silent sample.
const audio =
  "UklGRiYAAABXQVZFZm10IBAAAAABAAEAgD4AAAB9AAACABAAZGF0YQIAAAAAAA==";
// Shaped like a JWT so that the seed publisher sends it to Auth.
const rejectedJwt = "Bearer fixture.rejected.session";

const environment: Record<string, string> = {
  SUPABASE_URL: projectUrl,
  SUPABASE_ANON_KEY: "fixture-public",
  SUPABASE_SERVICE_ROLE_KEY: "fixture-server",
  ANTHROPIC_API_KEY: "fixture-provider",
  OPENAI_API_KEY: "fixture-provider",
  ELEVENLABS_API_KEY: "fixture-provider",
};

// The retired endpoint has no credential to refuse: its 410 test stands in.
const retired = "elevenlabs-proxy";

const functions: Array<{
  name: string;
  handler: Handler;
  body: Record<string, unknown>;
  refused: number;
}> = [
  {
    name: "audio-provision",
    handler: (request) => handleAudioProvision(request),
    body: { variant_id: "20000000-0000-4000-8000-000000000001" },
    refused: 401,
  },
  {
    name: "elevenlabs-stt-proxy",
    handler: handleElevenLabsStt,
    body: { audio_base64: audio, language: "ko" },
    refused: 401,
  },
  {
    name: "generate-grammar-exercises",
    handler: handleGrammarExercises,
    body: {
      target_rule: { title: "plural" },
      target_language: "en",
      words: [{ word: "fixture-word", category: "noun" }],
    },
    refused: 401,
  },
  {
    name: "seed-audio-publish",
    handler: (request) => handleSeedAudioPublish(request),
    body: { items: [{ text: "bonjour", lang: "fr" }] },
    refused: 403,
  },
  {
    name: "vocab-assistant",
    handler: handleVocabAssistant,
    body: {
      mode: "translate",
      sourceLang: "fr",
      targetLang: "en",
      word: "fixture-word",
    },
    refused: 401,
  },
  {
    name: "whisper-proxy",
    handler: handleWhisper,
    body: { audio_base64: audio, language: "ko" },
    refused: 401,
  },
];

async function withServer(
  run: (calls: string[]) => Promise<void>,
): Promise<void> {
  const previous = Object.keys(environment).map((name) =>
    [name, Deno.env.get(name)] as const
  );
  for (const [name, value] of Object.entries(environment)) {
    Deno.env.set(name, value);
  }
  const originalFetch = globalThis.fetch;
  const calls: string[] = [];
  globalThis.fetch = (input) => {
    const url = new URL(input instanceof Request ? input.url : String(input));
    calls.push(`${url.origin}${url.pathname}`);
    // Auth rejects every credential; anything else must never be reached.
    if (url.origin === projectUrl && url.pathname.startsWith("/auth/v1/")) {
      return Promise.resolve(
        Response.json({ msg: "invalid JWT" }, { status: 401 }),
      );
    }
    return Promise.resolve(Response.json({ allowed: true }));
  };
  try {
    await run(calls);
  } finally {
    globalThis.fetch = originalFetch;
    for (const [name, value] of previous) {
      if (value === undefined) Deno.env.delete(name);
      else Deno.env.set(name, value);
    }
  }
}

const post = (body: Record<string, unknown>, authorization?: string) =>
  new Request("https://edge.invalid", {
    method: "POST",
    headers: authorization ? { Authorization: authorization } : {},
    body: JSON.stringify(body),
  });

Deno.test("every deployable function has its refusal test (list B2)", () => {
  const tested = [...functions.map(({ name }) => name), retired].sort();
  if (JSON.stringify(tested) !== JSON.stringify([...deployable].sort())) {
    throw new Error(`refusal tests cover ${tested}, not ${deployable}`);
  }
});

for (const { name, handler, body, refused } of functions) {
  Deno.test(`${name} refuses a request without a credential`, async () => {
    await withServer(async (calls) => {
      const response = await handler(post(body));
      await response.body?.cancel();
      if (response.status !== refused) {
        throw new Error(`${name} answered ${response.status}, not ${refused}`);
      }
      if (calls.length !== 0) {
        throw new Error(`${name} called ${calls.join()} without a credential`);
      }
    });
  });

  Deno.test(`${name} refuses a credential that Auth rejects`, async () => {
    await withServer(async (calls) => {
      const response = await handler(post(body, rejectedJwt));
      await response.body?.cancel();
      if (response.status !== refused) {
        throw new Error(`${name} answered ${response.status}, not ${refused}`);
      }
      if (
        calls.length === 0 ||
        !calls.every((call) => call.startsWith(`${projectUrl}/auth/v1/`))
      ) {
        throw new Error(`${name} went past Auth: ${calls.join()}`);
      }
    });
  });
}

Deno.test(`${retired} answers 410 to every request`, async () => {
  await withServer(async (calls) => {
    // The handler ignores the request: credential or not, the answer is 410.
    const response = handleRetiredTts();
    const payload = await response.json();
    if (
      response.status !== 410 ||
      payload.error !== "Endpoint retired; use audio-provision" ||
      response.headers.get("Access-Control-Allow-Origin") !== "*"
    ) throw new Error("The retired TTS endpoint did not answer 410");
    if (calls.length !== 0) throw new Error("The retired endpoint called out");
  });
});
