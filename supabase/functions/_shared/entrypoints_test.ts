// Layer SF — each deployable function's index.ts serves its own handler.
import functions from "../deployable-functions.json" with { type: "json" };

// Literal imports keep each entry point in the checked module graph, so the
// test needs no read permission.
const entryPoints: Record<string, () => Promise<unknown>> = {
  "audio-provision": () => import("../audio-provision/index.ts"),
  "elevenlabs-proxy": () => import("../elevenlabs-proxy/index.ts"),
  "elevenlabs-stt-proxy": () => import("../elevenlabs-stt-proxy/index.ts"),
  "generate-grammar-exercises": () =>
    import("../generate-grammar-exercises/index.ts"),
  "seed-audio-publish": () => import("../seed-audio-publish/index.ts"),
  "vocab-assistant": () => import("../vocab-assistant/index.ts"),
  "whisper-proxy": () => import("../whisper-proxy/index.ts"),
};

Deno.test("every deployable function has its entry point under test", () => {
  if (
    JSON.stringify(Object.keys(entryPoints).sort()) !==
      JSON.stringify([...functions].sort())
  ) throw new Error("deployable-functions.json and this test differ");
});

for (const name of functions) {
  Deno.test(`${name}/index.ts registers one handler`, async () => {
    const realServe = Deno.serve;
    const served: Array<(request: Request) => Response | Promise<Response>> =
      [];
    // deno-lint-ignore no-explicit-any
    (Deno as any).serve = (handler: (request: Request) => Response) => {
      served.push(handler);
      return { finished: Promise.resolve() };
    };
    try {
      await entryPoints[name]();
    } finally {
      // deno-lint-ignore no-explicit-any
      (Deno as any).serve = realServe;
    }
    if (served.length !== 1) {
      throw new Error(`${name} registered ${served.length} handlers`);
    }
    // A GET needs no credential, quota or provider: the answer comes from the
    // function's own handler (405, or 410 for the retired endpoint).
    const response = await served[0](
      new Request("https://edge.invalid", { method: "GET" }),
    );
    await response.body?.cancel();
    const expected = name === "elevenlabs-proxy" ? 410 : 405;
    if (response.status !== expected) {
      throw new Error(`${name} answered ${response.status}, not ${expected}`);
    }
  });
}
