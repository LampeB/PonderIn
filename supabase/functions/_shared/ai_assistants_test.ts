// Layer SF — vocab-assistant and generate-grammar-exercises with a fake Auth,
// quota and Anthropic: input checks, quota outcomes and provider answers.
import { handleGrammarExercises } from "../generate-grammar-exercises/handler.ts";
import { handleVocabAssistant } from "../vocab-assistant/handler.ts";

type Handler = (request: Request) => Response | Promise<Response>;

const environment: Record<string, string | undefined> = {
  SUPABASE_URL: "https://supabase.invalid",
  SUPABASE_ANON_KEY: "fixture-public",
  SUPABASE_SERVICE_ROLE_KEY: "fixture-server",
  ANTHROPIC_API_KEY: "fixture-provider",
  ANTHROPIC_AUTH_TOKEN: undefined,
  ANTHROPIC_BASE_URL: undefined,
};

interface Fake {
  quota: Response | (() => Response);
  provider: () => Response;
  providerBodies: Array<Record<string, unknown>>;
  quotaCalls: number;
}

const message = (text: string) =>
  Response.json({
    id: "msg_fixture",
    type: "message",
    role: "assistant",
    model: "claude-haiku-4-5",
    content: [{ type: "text", text }],
    stop_reason: "end_turn",
    stop_sequence: null,
    usage: { input_tokens: 1, output_tokens: 1 },
  });

async function withFake(
  configure: Partial<Pick<Fake, "quota" | "provider">>,
  run: (fake: Fake) => Promise<void>,
): Promise<void> {
  const fake: Fake = {
    quota: () => Response.json({ allowed: true }),
    provider: () => message("{}"),
    providerBodies: [],
    quotaCalls: 0,
    ...configure,
  };
  const previous = Object.keys(environment).map((name) =>
    [name, Deno.env.get(name)] as const
  );
  const setEnv = (name: string, value: string | undefined) => {
    if (value === undefined) Deno.env.delete(name);
    else Deno.env.set(name, value);
  };
  for (const [name, value] of Object.entries(environment)) setEnv(name, value);
  const realFetch = globalThis.fetch;
  globalThis.fetch = async (target, init) => {
    const request = new Request(target, init);
    const { hostname, pathname } = new URL(request.url);
    if (hostname === "supabase.invalid" && pathname === "/auth/v1/user") {
      return Response.json({ id: "fixture-user" });
    }
    if (
      hostname === "supabase.invalid" &&
      pathname === "/rest/v1/rpc/consume_provider_quota"
    ) {
      fake.quotaCalls++;
      return typeof fake.quota === "function" ? fake.quota() : fake.quota;
    }
    if (hostname === "api.anthropic.com" && pathname === "/v1/messages") {
      fake.providerBodies.push(await request.json());
      return fake.provider();
    }
    throw new Error(`Unexpected test request: ${request.url}`);
  };
  try {
    await run(fake);
  } finally {
    globalThis.fetch = realFetch;
    for (const [name, value] of previous) setEnv(name, value);
  }
}

const post = (body: unknown, method = "POST") =>
  new Request("https://edge.invalid", {
    method,
    headers: { Authorization: "Bearer fixture-user-token" },
    body: method === "GET"
      ? undefined
      : typeof body === "string"
      ? body
      : JSON.stringify(body),
  });

function expect(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

const translate = {
  mode: "translate",
  sourceLang: "fr",
  targetLang: "ko",
  word: "pomme",
};
const grammar = {
  target_rule: { title: "plural" },
  target_language: "en",
  words: [{ word: "apple", category: "noun" }],
};

for (
  const [label, handler, valid, invalidInputs] of [
    ["vocab-assistant", handleVocabAssistant, translate, [
      { ...translate, mode: "explain" },
      { ...translate, sourceLang: "xx" },
      { ...translate, word: "" },
      { ...translate, theme: "x".repeat(257) },
      { ...translate, existingWords: "pomme" },
      { ...translate, existingWords: Array(81).fill("mot") },
      { ...translate, mode: "suggest", existingPairs: [{ source: "a" }] },
      { ...translate, mode: "suggest", count: 21 },
      { ...translate, mode: "suggest", count: 1.5 },
    ]],
    ["generate-grammar-exercises", handleGrammarExercises, grammar, [
      { ...grammar, words: "apple" },
      { ...grammar, words: Array(81).fill({ word: "a", category: "noun" }) },
      { ...grammar, words: [] },
      { ...grammar, target_rule: undefined },
      { ...grammar, target_language: undefined },
      { ...grammar, mastered_rules: "plural" },
    ]],
  ] as Array<[string, Handler, Record<string, unknown>, unknown[]]>
) {
  Deno.test(`${label} refuses other methods, bad JSON and invalid input before quota`, async () => {
    await withFake({}, async (fake) => {
      const responses = [
        await handler(post(valid, "GET")),
        await handler(post("{not json")),
        await handler(post("[1, 2]")),
        ...await Promise.all(
          invalidInputs.map((input) => handler(post(input))),
        ),
      ];
      expect(responses[0].status === 405, `${label}: GET was not refused`);
      for (const response of responses.slice(1)) {
        expect(
          response.status === 400,
          `${label}: ${response.status} for bad input`,
        );
      }
      await Promise.all(responses.map((response) => response.body?.cancel()));
      expect(fake.quotaCalls === 0, `${label}: bad input spent quota`);
      expect(
        fake.providerBodies.length === 0,
        `${label}: bad input reached AI`,
      );
    });
  });

  for (
    const [quota, status] of [
      [Response.json({ allowed: false }), 429],
      [new Response("down", { status: 500 }), 503],
    ] as const
  ) {
    Deno.test(`${label} answers ${status} when the quota says so`, async () => {
      await withFake({ quota }, async (fake) => {
        const response = await handler(post(valid));
        await response.body?.cancel();
        expect(response.status === status, `${label}: ${response.status}`);
        expect(fake.providerBodies.length === 0, `${label}: AI called`);
      });
    });
  }
}

Deno.test("vocab-assistant returns the provider's translations", async () => {
  const answer = {
    translations: [{ text: "사과", note: "" }],
    voiceFriendly: [],
  };
  await withFake(
    { provider: () => message(JSON.stringify(answer)) },
    async (fake) => {
      const response = await handleVocabAssistant(post({
        ...translate,
        theme: "fruits",
        existingWords: ["poire"],
      }));
      expect(response.status === 200, `translate: ${response.status}`);
      expect(
        JSON.stringify(await response.json()) === JSON.stringify(answer),
        "translate answer changed on the way",
      );
      const sent = JSON.parse(
        (fake.providerBodies[0].messages as Array<{ content: string }>)[0]
          .content,
      );
      expect(
        sent.word === "pomme" && sent.theme === "fruits" &&
          sent.existing_words[0] === "poire",
        "the learner's word did not reach the provider",
      );
    },
  );
});

Deno.test("vocab-assistant returns the provider's suggestions", async () => {
  const answer = {
    theme: "fruits",
    suggestions: [{ source: "poire", target: "배" }],
  };
  await withFake(
    { provider: () => message(JSON.stringify(answer)) },
    async (fake) => {
      const response = await handleVocabAssistant(post({
        mode: "suggest",
        sourceLang: "fr",
        targetLang: "ko",
        existingPairs: [{ source: "pomme", target: "사과" }],
        count: 3,
      }));
      expect(response.status === 200, `suggest: ${response.status}`);
      expect(
        JSON.stringify(await response.json()) === JSON.stringify(answer),
        "suggest answer changed on the way",
      );
      expect(
        String(fake.providerBodies[0].system).includes("suggest 3 NEW"),
        "the requested count did not reach the provider",
      );
    },
  );
});

Deno.test("vocab-assistant hides provider failures behind a stable 502", async () => {
  await withFake(
    { provider: () => message("not json") },
    async () => {
      const response = await handleVocabAssistant(post(translate));
      expect(response.status === 502, `provider failure: ${response.status}`);
      expect(
        (await response.json()).error === "Assistant unavailable",
        "provider failure leaked details",
      );
    },
  );
});

Deno.test("generate-grammar-exercises returns the provider's exercises", async () => {
  const answer =
    '{"exercises":[{"prompt":"p","expected":"e","accepted":["e"]}]}';
  await withFake({ provider: () => message(answer) }, async (fake) => {
    const response = await handleGrammarExercises(
      post({ ...grammar, count: 99 }),
    );
    expect(response.status === 200, `grammar: ${response.status}`);
    expect(await response.text() === answer, "exercises changed on the way");
    const sent = JSON.parse(
      (fake.providerBodies[0].messages as Array<{ content: string }>)[0]
        .content,
    );
    expect(sent.count === 30, "the exercise count is not capped at 30");
    expect(sent.prompt_language === "en", "default prompt language changed");
  });
});

Deno.test("generate-grammar-exercises answers an empty list without text", async () => {
  await withFake(
    {
      provider: () =>
        Response.json({
          id: "msg_fixture",
          type: "message",
          role: "assistant",
          model: "claude-haiku-4-5",
          content: [],
          stop_reason: "end_turn",
          stop_sequence: null,
          usage: { input_tokens: 1, output_tokens: 0 },
        }),
    },
    async () => {
      const response = await handleGrammarExercises(post(grammar));
      expect(response.status === 200, `grammar: ${response.status}`);
      expect(
        await response.text() === '{"exercises":[]}',
        "an empty provider answer is not an empty list",
      );
    },
  );
});
