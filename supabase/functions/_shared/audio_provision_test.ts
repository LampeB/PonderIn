// Layer SF — audio-provision provisions a clip once, then serves the cache.
import { handleAudioProvision } from "../audio-provision/handler.ts";
import { redirectFixture } from "./redirect_fixture.ts";

const owner = "10000000-0000-4000-8000-000000000001";
const otherOwner = "10000000-0000-4000-8000-000000000002";
const variantId = "20000000-0000-4000-8000-000000000001";
const bonjourSeedPath =
  "seed/v1/fr/f9ffc90da2643f29246f9dda5aec4c2e4e3abbf1ef5e77b44e69ba6b16780be0.mp3";
const seedReceipt = { id: "fixture-storage-object", version: "stored-version" };
const bonjourPrivatePath = `users/${owner}/${variantId}/${
  bonjourSeedPath.split("/").at(-1)
}`;
const projectUrl = "https://supabase.invalid";
const request = () =>
  new Request("https://edge.invalid", {
    method: "POST",
    headers: { Authorization: "Bearer fixture-session" },
    body: JSON.stringify({ variant_id: variantId }),
  });

function expect(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

class AudioServer {
  word = "premier";
  lang = "fr";
  attached: string | null = null;
  attachedVoice: string | null = null;
  seedManifest: Partial<typeof seedReceipt> | null = null;
  seedStorage: typeof seedReceipt | null = null;
  seedLookupStatus = 200;
  parentDeletedDuringUpdate = false;
  missingVariant = false;
  variantOwner = owner;
  variantDeleted = false;
  conceptDeleted = false;
  listDeleted = false;
  scopedReads = 0;
  quotaCalls = 0;
  storageCalls = 0;
  ambiguousMissingAt = 0;
  readonly signals: Array<
    { path: string; signal: AbortSignal | null | undefined }
  > = [];
  readonly ttsCalls: string[] = [];
  readonly ttsPaths: string[] = [];
  readonly leases: string[] = [];
  readonly activeLeases = new Map<string, string>();
  readonly released: string[] = [];
  readonly uploads = new Map<string, string>();
  storageStatus = (_path: string): number => 404;
  beforeAttach = () => {};
  beforeUpload = (_signal?: AbortSignal | null): Promise<void> =>
    Promise.resolve();
  synthesize = (word: string): Promise<Response> =>
    Promise.resolve(new Response(word));

  fetch: typeof fetch = async (target, init) => {
    const url = new URL(String(target));
    const method = init?.method ?? "GET";
    const path = url.pathname;
    this.signals.push({ path, signal: init?.signal });
    if (url.hostname === "api.elevenlabs.io") {
      const { text } = JSON.parse(String(init?.body));
      this.ttsCalls.push(text);
      this.ttsPaths.push(path);
      return await this.synthesize(text);
    }
    if (path === "/auth/v1/user") return Response.json({ id: owner });
    if (path === "/rest/v1/word_variants" && method === "GET") {
      const { searchParams } = url;
      expect(
        searchParams.get("select")?.includes(
          "concept:concepts!inner(list:vocabulary_lists!inner())",
        ) && searchParams.get("id") === `eq.${variantId}` &&
          searchParams.get("owner_id") === `eq.${owner}` &&
          searchParams.get("concept.list.owner_id") === `eq.${owner}` &&
          searchParams.get("is_deleted") === "eq.false" &&
          searchParams.get("concept.is_deleted") === "not.is.true" &&
          searchParams.get("concept.list.is_deleted") === "not.is.true",
        "Variant query lost owner or active-content filters",
      );
      this.scopedReads++;
      if (
        this.missingVariant || this.variantOwner !== owner ||
        this.variantDeleted || this.conceptDeleted || this.listDeleted
      ) return Response.json([]);
      return Response.json([{
        id: variantId,
        word: this.word,
        lang_code: this.lang,
      }]);
    }
    if (path === "/rest/v1/word_variants" && method === "PATCH") {
      this.beforeAttach();
      const { searchParams } = url;
      expect(
        searchParams.get("id") === `eq.${variantId}` &&
          searchParams.get("owner_id") === `eq.${owner}`,
        "Update lost variant/owner filters",
      );
      expect(
        searchParams.get("is_deleted") === "eq.false",
        "Update lost active-row filter",
      );
      if (
        searchParams.get("word") !== `eq.${this.word}` ||
        searchParams.get("lang_code") !== `eq.${this.lang}`
      ) {
        return Response.json([]);
      }
      if (!this.parentDeletedDuringUpdate) {
        const patch = JSON.parse(String(init?.body));
        this.attached = patch.audio_path;
        this.attachedVoice = patch.audio_voice_id;
      }
      return Response.json([{
        id: variantId,
        audio_path: this.attached,
        is_deleted: this.parentDeletedDuringUpdate,
      }]);
    }
    if (path === "/rest/v1/published_audio_assets") {
      // The raw service-role query would also see a path-only legacy row.
      return Response.json(
        this.seedManifest ? [{ path: bonjourSeedPath }] : [],
      );
    }
    if (path === "/rest/v1/rpc/seed_audio_is_published") {
      const { p_path } = JSON.parse(String(init?.body));
      if (this.word === "bonjour") {
        expect(p_path === bonjourSeedPath, "Wrong catalog path for bonjour");
      }
      if (this.seedLookupStatus !== 200) {
        return Response.json({}, { status: this.seedLookupStatus });
      }
      const proven = this.seedManifest && this.seedStorage &&
        this.seedManifest.id === this.seedStorage.id &&
        this.seedManifest.version === this.seedStorage.version;
      return Response.json(proven === true);
    }
    const infoPrefix = "/storage/v1/object/info/vocab-audio/";
    if (path.startsWith(infoPrefix)) {
      this.storageCalls++;
      if (this.storageCalls === this.ambiguousMissingAt) {
        return Response.json({}, { status: 404 });
      }
      const objectPath = path.slice(infoPrefix.length);
      if (objectPath === bonjourSeedPath && this.seedStorage) {
        return Response.json(this.seedStorage);
      }
      const status = this.storageStatus(objectPath);
      if (status === 404) {
        return Response.json({ code: "NoSuchKey" }, { status });
      }
      if (status === 400) {
        return Response.json({ code: "NoSuchKey", statusCode: "404" }, {
          status,
        });
      }
      return Response.json({}, { status });
    }
    const uploadPrefix = "/storage/v1/object/vocab-audio/";
    if (path.startsWith(uploadPrefix) && method === "POST") {
      await this.beforeUpload(init?.signal);
      this.uploads.set(
        path.slice(uploadPrefix.length),
        new TextDecoder().decode(init?.body as Uint8Array),
      );
      return Response.json({ Id: "fixture-object", Key: path });
    }
    if (path === "/rest/v1/rpc/acquire_audio_generation") {
      const { p_path } = JSON.parse(String(init?.body));
      if (this.activeLeases.has(p_path)) return Response.json(null);
      this.leases.push(p_path);
      const token = `lease-${this.leases.length}`;
      this.activeLeases.set(p_path, token);
      return Response.json(token);
    }
    if (path === "/rest/v1/rpc/release_audio_generation") {
      const { p_path, p_token } = JSON.parse(String(init?.body));
      expect(
        this.activeLeases.get(p_path) === p_token,
        "Lease release lost token",
      );
      this.activeLeases.delete(p_path);
      this.released.push(p_path);
      return Response.json(true);
    }
    if (path === "/rest/v1/rpc/consume_provider_quota") {
      const input = JSON.parse(String(init?.body));
      expect(
        input.p_user_id === owner && input.p_metric === "audio_provision",
        "Invalid audio quota identity or metric",
      );
      this.quotaCalls++;
      return Response.json({ allowed: true });
    }
    throw new Error(`Unexpected ${method} ${url}`);
  };
}

async function withAudioServer(test: (server: AudioServer) => Promise<void>) {
  const env = {
    SUPABASE_URL: projectUrl,
    SUPABASE_ANON_KEY: "fixture-public",
    SUPABASE_SERVICE_ROLE_KEY: "fixture-admin",
    ELEVENLABS_API_KEY: "fixture-provider",
  };
  const previous = Object.keys(env).map((name) =>
    [name, Deno.env.get(name)] as const
  );
  const originalFetch = globalThis.fetch;
  const server = new AudioServer();
  globalThis.fetch = server.fetch;
  for (const [key, value] of Object.entries(env)) Deno.env.set(key, value);
  try {
    await test(server);
  } finally {
    globalThis.fetch = originalFetch;
    for (const [key, value] of previous) {
      if (value === undefined) Deno.env.delete(key);
      else Deno.env.set(key, value);
    }
  }
}

Deno.test("unavailable variants return an identical response before any paid or Storage work", () =>
  withAudioServer(async (server) => {
    const baseline = {
      missingVariant: false,
      variantOwner: owner,
      variantDeleted: false,
      conceptDeleted: false,
      listDeleted: false,
    };
    for (
      const change of [
        { missingVariant: true },
        { variantOwner: otherOwner },
        { variantDeleted: true },
        { conceptDeleted: true },
        { listDeleted: true },
      ]
    ) {
      Object.assign(server, baseline, change);
      const requestsBefore = server.signals.length;
      const result = await handleAudioProvision(request());
      expect(
        result.status === 404 &&
          await result.text() === '{"error":"Variant not found"}',
        "Variant availability changed the status or body",
      );
      expect(
        server.signals.slice(requestsBefore).map(({ path }) => path).join() ===
          "/auth/v1/user,/rest/v1/word_variants",
        "An unavailable variant reached a downstream service",
      );
    }
    expect(
      server.scopedReads === 5,
      "An unavailable variant was looked up without all filters",
    );
  }));

Deno.test("an older generation finishing last cannot replace the current clip", () =>
  withAudioServer(async (server) => {
    const started = Promise.withResolvers<void>();
    const finish = Promise.withResolvers<Response>();
    server.synthesize = (word) => {
      if (word !== "premier") return Promise.resolve(new Response(word));
      started.resolve();
      return finish.promise;
    };

    const old = handleAudioProvision(request());
    await Promise.race([
      started.promise,
      old.then(() => {
        throw new Error("Original clip did not reach the provider");
      }),
    ]);
    server.word = "새 단어";
    server.lang = "ko";

    try {
      const newer = await handleAudioProvision(request());
      const ready = await newer.json();
      expect(
        newer.status === 200 && ready.status === "ready",
        "Current clip was not ready",
      );
      expect(
        ready.word === server.word && ready.lang_code === server.lang,
        "Missing content in ready response",
      );
      expect(
        server.uploads.get(ready.audio_path) === server.word,
        "Current clip was not uploaded",
      );
      expect(
        server.attached === ready.audio_path,
        "Current clip was not attached",
      );
      finish.resolve(new Response("premier"));
      const stale = await old;
      const body = await stale.json();
      expect(
        stale.status === 409 && body.status === "stale" && !body.audio_path,
        "Original generation reported ready",
      );
      expect(
        server.attached === ready.audio_path,
        "A stale clip replaced the current one",
      );
      expect(
        server.leases.length === 2 && new Set(server.leases).size === 2,
        "Expected independent leases",
      );
      expect(
        server.released.length === 2 && server.released[0] === ready.audio_path,
        "Leases were not released in completion order",
      );
    } finally {
      finish.resolve(new Response("premier"));
      await old;
    }
  }));

for (const source of ["published", "private", "after lease"] as const) {
  Deno.test(`attachment rejects a stale ${source} cache hit`, () =>
    withAudioServer(async (server) => {
      if (source === "published") {
        server.seedManifest = seedReceipt;
        server.seedStorage = seedReceipt;
      }
      server.storageStatus = () =>
        source === "after lease" && server.storageCalls === 1 ? 404 : 200;
      server.beforeAttach = () => server.lang = "en";
      const result = await handleAudioProvision(request());
      expect(
        result.status === 409 && !(await result.json()).audio_path,
        "Cache hit returned stale audio",
      );
      expect(
        server.attached === null && server.ttsCalls.length === 0,
        "Cache hit changed the variant or regenerated audio",
      );
    }));
}

for (
  const { label, manifest, stored, expectedPath } of [
    {
      label: "path-only legacy manifest",
      manifest: {},
      stored: seedReceipt,
      expectedPath: bonjourPrivatePath,
    },
    {
      label: "replaced seed version",
      manifest: seedReceipt,
      stored: { ...seedReceipt, version: "different-version" },
      expectedPath: bonjourPrivatePath,
    },
    {
      label: "recreated seed object",
      manifest: seedReceipt,
      stored: { ...seedReceipt, id: "different-id" },
      expectedPath: bonjourPrivatePath,
    },
    {
      label: "attested seed version",
      manifest: seedReceipt,
      stored: seedReceipt,
      expectedPath: bonjourSeedPath,
    },
  ]
) {
  Deno.test(`provision resolves bonjour with a ${label}`, () =>
    withAudioServer(async (server) => {
      server.word = "bonjour";
      server.seedManifest = manifest;
      server.seedStorage = stored;
      server.storageStatus = () => 200;
      const result = await handleAudioProvision(request());
      expect(
        result.status === 200 &&
          (await result.json()).audio_path === expectedPath &&
          server.attached === expectedPath,
        "Returned and attached audio did not match publication proof",
      );
      const reads = server.signals.map(({ path }) => path);
      expect(
        reads.includes("/rest/v1/rpc/seed_audio_is_published") &&
          !reads.includes("/rest/v1/published_audio_assets") &&
          server.storageCalls === Number(expectedPath === bonjourPrivatePath) &&
          server.leases.length === 0 && server.quotaCalls === 0 &&
          server.ttsCalls.length === 0 && server.uploads.size === 0,
        "Seed verification fell back to raw presence or invoked paid work",
      );
    }));
}

Deno.test("a quarantined seed with no private cache generates only owner audio", () =>
  withAudioServer(async (server) => {
    server.word = "bonjour";
    server.seedManifest = {};
    server.seedStorage = seedReceipt;
    const result = await handleAudioProvision(request());
    expect(
      result.status === 200 &&
        (await result.json()).audio_path === bonjourPrivatePath &&
        server.leases.join() === bonjourPrivatePath &&
        [...server.uploads.keys()].join() === bonjourPrivatePath &&
        server.quotaCalls === 1 && server.ttsCalls.join() === "bonjour",
      "A private cache miss charged for or uploaded a seed replacement",
    );
  }));

Deno.test("an update tombstoned by its parent does not report ready", () =>
  withAudioServer(async (server) => {
    server.storageStatus = () => 200;
    server.parentDeletedDuringUpdate = true;
    const result = await handleAudioProvision(request());
    expect(
      result.status === 409 && !(await result.json()).audio_path,
      "Tombstoned row returned ready audio",
    );
  }));

for (
  const source of ["publication lookup", "private", "after lease"] as const
) {
  Deno.test(`a ${source} outage cannot generate audio or debit quota`, () =>
    withAudioServer(async (server) => {
      if (source === "publication lookup") server.seedLookupStatus = 503;
      server.storageStatus = () =>
        source === "after lease" && server.storageCalls === 1 ? 404 : 503;
      const result = await handleAudioProvision(request());
      expect(result.status === 503, "A Storage outage did not fail closed");
      expect(
        server.quotaCalls === 0 && server.ttsCalls.length === 0,
        "A Storage outage reached quota or TTS",
      );
      expect(
        server.released.length === Number(source === "after lease"),
        "An acquired lease was left open",
      );
    }));
}

for (const attempt of [1, 2] as const) {
  Deno.test(`an empty HTTP 404 on cache check ${attempt} cannot debit quota or render`, () =>
    withAudioServer(async (server) => {
      server.ambiguousMissingAt = attempt;
      const result = await handleAudioProvision(request());
      expect(
        result.status === 503,
        "An unqualified 404 was mistaken for a missing clip",
      );
      expect(
        server.storageCalls === attempt && server.quotaCalls === 0 &&
          server.ttsCalls.length === 0,
        "Ambiguous Storage response reached quota or TTS",
      );
      expect(
        server.released.length === attempt - 1,
        "Lease was not released after a confirmed pre-provider stop",
      );
    }));
}

Deno.test("Storage's wrapped NoSuchKey triggers generation", () =>
  withAudioServer(async (server) => {
    server.storageStatus = () => 400;
    const result = await handleAudioProvision(request());
    expect(result.status === 200, "Wrapped object-missing error was rejected");
    expect(
      server.quotaCalls === 1 && server.ttsCalls.length === 1,
      "Confirmed absence did not generate one clip",
    );
  }));

Deno.test("same-clip retries cannot reach the provider during an unconfirmed timed-out upload", () =>
  withAudioServer(async (server) => {
    const deadline = new AbortController();
    const uploadStarted = Promise.withResolvers<void>();
    server.beforeUpload = (signal) => {
      expect(
        signal === deadline.signal,
        "Storage upload did not receive the lease deadline",
      );
      uploadStarted.resolve();
      return new Promise((_, reject) =>
        signal.addEventListener("abort", () => reject(signal.reason), {
          once: true,
        })
      );
    };
    const first = handleAudioProvision(request(), () => deadline.signal);
    try {
      await Promise.race([
        uploadStarted.promise,
        first.then(() => {
          throw new Error(
            "First request did not reach the blocked Storage upload",
          );
        }),
      ]);
      const firstSignals = server.signals;
      const leased = firstSignals.slice(
        firstSignals.findIndex(({ path }) =>
          path.endsWith("/acquire_audio_generation")
        ),
      );
      expect(
        leased.length === 5 &&
          leased.every(({ signal }) => signal === deadline.signal),
        "Acquire, Storage recheck, quota, provider and upload must share one deadline",
      );
      expect(
        (await handleAudioProvision(request())).status === 429,
        "Overlapping request took the active lease",
      );
      deadline.abort();
      expect(
        (await first).status === 503,
        "Timed-out upload did not return an unavailable response",
      );
      expect(
        (await handleAudioProvision(request())).status === 429,
        "Timeout released an unconfirmed render for retry",
      );
      expect(
        server.ttsCalls.length === 1 && server.quotaCalls === 1,
        "Competing requests reached quota or TTS",
      );
      expect(
        server.released.length === 0 && server.uploads.size === 0,
        "Unconfirmed upload released the lease or wrote an object",
      );
    } finally {
      deadline.abort();
      await first;
    }
  }));

for (const lang of ["toString", "valueOf", "de"]) {
  Deno.test(`provision uses the configured fallback for ${lang}`, () =>
    withAudioServer(async (server) => {
      server.lang = lang;
      const result = await handleAudioProvision(request());
      const body = await result.json();
      expect(
        result.status === 200 && body.lang_code === lang &&
          server.ttsPaths.join() ===
            "/v1/text-to-speech/XB0fDUnXU5powFXDhCwa" &&
          server.attachedVoice === "Charlotte" && server.quotaCalls === 1,
        "The fallback voice did not reach generation and attachment",
      );
    }));
}

Deno.test("audio client refuses a redirect from the server-role RPC", () =>
  withAudioServer(async (server) => {
    const redirect = redirectFixture(
      307,
      (url) => url.pathname.endsWith("/seed_audio_is_published"),
      server.fetch,
    );
    globalThis.fetch = redirect.transport;
    const result = await handleAudioProvision(request());
    const sent = redirect.originalRequest();
    expect(
      result.status === 503 && sent.headers.get("apikey") === "fixture-admin" &&
        sent.method === "POST" && server.storageCalls === 0 &&
        server.quotaCalls === 0 && server.ttsCalls.length === 0,
      "A redirected server RPC advanced to paid work",
    );
  }));

Deno.test("provision refuses to resend vocabulary to a redirect", () =>
  withAudioServer(async (server) => {
    const redirect = redirectFixture(
      308,
      (url) => url.hostname === "api.elevenlabs.io",
      server.fetch,
    );
    globalThis.fetch = redirect.transport;
    const result = await handleAudioProvision(request());
    const sent = redirect.originalRequest();
    expect(
      result.status === 502 &&
        sent.headers.get("xi-api-key") === "fixture-provider" &&
        (await sent.json()).text === server.word &&
        server.quotaCalls === 1 && server.uploads.size === 0 &&
        server.released.length === 0,
      "A redirected render uploaded audio or released an uncertain lease",
    );
  }));
