// node --test tool/staging-relay/test_worker.mjs
import assert from 'node:assert/strict';
import test from 'node:test';
import worker from './worker.mjs';

const upstream = 'https://example-ref.supabase.co';

function capture() {
  const seen = [];
  globalThis.fetch = async (request, init) => {
    seen.push({ request, init });
    return new Response('ok');
  };
  return seen;
}

test('relays path, query, method, headers and body to the project', async () => {
  const seen = capture();
  const request = new Request('https://staging.acme.workers.dev/auth/v1/token?grant_type=password', {
    method: 'POST',
    headers: { apikey: 'anon', 'content-type': 'application/json' },
    body: '{"email":"a@example.invalid"}',
  });
  const response = await worker.fetch(request, { SUPABASE_URL: upstream });
  assert.equal(await response.text(), 'ok');
  const { request: sent, init } = seen[0];
  assert.equal(sent.url, `${upstream}/auth/v1/token?grant_type=password`);
  assert.equal(sent.method, 'POST');
  assert.equal(sent.headers.get('apikey'), 'anon');
  assert.equal(await sent.text(), '{"email":"a@example.invalid"}');
  assert.equal(init.redirect, 'manual');
});

test('refuses to relay without an https project URL', async () => {
  const seen = capture();
  const request = new Request('https://staging.acme.workers.dev/rest/v1/');
  for (const env of [{}, { SUPABASE_URL: 'http://example-ref.supabase.co' }]) {
    assert.equal((await worker.fetch(request, env)).status, 503);
  }
  assert.equal(seen.length, 0);
});
