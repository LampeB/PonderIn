"""Layer SL (B4): the real Supabase stack answers as the B3 rules say.

Run against the disposable local stack that tool/local-supabase.py starts:

    python3 tool/local-supabase.py start <workdir>
    python3 supabase/tests/local_stack.py <workdir>

It reads <workdir>/status.json and refuses any API or database that is not on
this machine. Each B4 list of docs/tests/writing-tests.md §1.3 is checked:
the account journeys of the app, every storage bucket (read from the live
`storage.buckets`), every deployable Edge function (read from
supabase/functions/deployable-functions.json) and the most sensitive B3 rules
through the REST API. Requests that pass authentication stop before any
provider: the user's quota is full, or the request names no real variant or
item, so no AI or audio service is ever called.
"""
import base64
import hashlib
import hmac
import json
import os
import struct
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LOCAL_HOSTS = {'127.0.0.1', 'localhost'}
QUOTA_METRICS = ('cloud_stt', 'translate', 'suggest', 'grammar_exercises')


class Stack:
    def __init__(self, status: dict):
        self.status = status
        self.api = status['API_URL']
        self.anon = status['ANON_KEY']
        self.results: list[tuple[str, str, bool, str]] = []

    # --- transport -------------------------------------------------------
    def call(self, method: str, path: str, body=None, token=None, apikey=True,
             headers=None, raw: bytes | None = None, content_type='application/json'):
        sent = {}
        if apikey:
            sent['apikey'] = self.anon if apikey is True else apikey
        if token:
            sent['Authorization'] = f'Bearer {token}'
        data = raw
        if body is not None:
            data = json.dumps(body).encode()
        if data is not None:
            sent['Content-Type'] = content_type
        sent.update(headers or {})
        request = urllib.request.Request(self.api + path, method=method, data=data, headers=sent)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return response.status, response.read()
        except urllib.error.HTTPError as error:
            return error.code, error.read()
        except (urllib.error.URLError, OSError) as error:
            # A transport failure is a failed case, not a crash without summary.
            return 0, f'transport error: {error}'.encode()

    def sql(self, statement: str) -> str:
        return subprocess.run(
            ['psql', self.status['DB_URL'], '-XqAt', '-v', 'ON_ERROR_STOP=1', '-c', statement],
            check=True, capture_output=True, text=True, timeout=30).stdout.strip()

    # --- bookkeeping -----------------------------------------------------
    def check(self, group: str, case: str, ok: bool, detail: str = '') -> None:
        self.results.append((group, case, ok, detail))

    def expect(self, group: str, case: str, response, status: int, contains: str = '') -> None:
        code, body = response
        text = body.decode('utf-8', 'replace')
        ok = code == status and contains in text
        shown = text[:160].encode('ascii', 'backslashreplace').decode().replace('|', '/')
        self.check(group, case, ok, '' if ok else f'got {code} {shown}, expected {status} {contains!r}')

    # --- helpers -----------------------------------------------------------
    def sign_up(self, label: str) -> dict:
        email = f'b4-{label}-{uuid.uuid4().hex[:12]}@example.invalid'
        code, body = self.call('POST', '/auth/v1/signup', {
            'email': email, 'password': 'b4-password-' + label,
            'data': {'username': f'b4{label}{uuid.uuid4().hex[:8]}'}})
        session = json.loads(body) if code == 200 else {}
        session['email'] = email
        session['password'] = 'b4-password-' + label
        session['status'] = code
        return session

    def hs256(self, claims: dict) -> str:
        def part(value: dict) -> str:
            raw = json.dumps(value, separators=(',', ':')).encode()
            return base64.urlsafe_b64encode(raw).rstrip(b'=').decode()
        message = part({'alg': 'HS256', 'typ': 'JWT'}) + '.' + part(claims)
        signature = hmac.new(self.status['JWT_SECRET'].encode(), message.encode(), hashlib.sha256).digest()
        return message + '.' + base64.urlsafe_b64encode(signature).rstrip(b'=').decode()


def claims_of(token: str) -> dict:
    payload = token.split('.')[1]
    return json.loads(base64.urlsafe_b64decode(payload + '=' * (-len(payload) % 4)))


def silent_wav() -> str:
    """Half a second of 16 kHz mono PCM16, the mobile capture contract."""
    samples = b'\x00\x00' * 8000
    header = b'RIFF' + struct.pack('<I', 36 + len(samples)) + b'WAVE'
    header += b'fmt ' + struct.pack('<IHHIIHH', 16, 1, 1, 16000, 32000, 2, 16)
    header += b'data' + struct.pack('<I', len(samples))
    return base64.b64encode(header + samples).decode()


def accounts(stack: Stack) -> dict:
    """Each account journey the app uses (lib/data/datasources/remote/auth_remote_datasource.dart)."""
    group = 'account'
    user = stack.sign_up('journey')
    stack.check(group, 'sign-up returns a session', user['status'] == 200 and 'access_token' in user,
                f'got {user["status"]}')
    if 'access_token' not in user:
        return user
    stack.expect(group, 'sign-in with the password', stack.call(
        'POST', '/auth/v1/token?grant_type=password',
        {'email': user['email'], 'password': user['password']}), 200, 'access_token')
    stack.expect(group, 'sign-in with a wrong password is refused', stack.call(
        'POST', '/auth/v1/token?grant_type=password',
        {'email': user['email'], 'password': 'not-the-password'}), 400, 'invalid_credentials')
    stack.expect(group, 'refresh returns a new session', stack.call(
        'POST', '/auth/v1/token?grant_type=refresh_token',
        {'refresh_token': user['refresh_token']}), 200, 'access_token')

    claims = claims_of(user['access_token'])
    now = int(time.time())
    fresh = stack.hs256({**claims, 'iat': now, 'exp': now + 600})
    expired = stack.hs256({**claims, 'iat': now - 3600, 'exp': now - 60})
    # The same claims and key are accepted when fresh, so the refusal is the expiry.
    stack.expect(group, 'a fresh token is accepted (control)', stack.call(
        'GET', '/auth/v1/user', token=fresh), 200, claims['sub'])
    stack.expect(group, 'an expired token is refused by Auth', stack.call(
        'GET', '/auth/v1/user', token=expired), 403, 'token is expired')
    stack.expect(group, 'an expired token is refused by the REST API', stack.call(
        'GET', '/rest/v1/vocabulary_lists?select=id', token=expired), 401, 'JWT expired')

    code, body = stack.call('POST', '/auth/v1/token?grant_type=password',
                            {'email': user['email'], 'password': user['password']})
    session = json.loads(body) if code == 200 else {}
    if 'access_token' not in session:
        stack.check(group, 'sign-in before sign-out', False, f'got {code}')
        return user
    stack.expect(group, 'sign-out', stack.call('POST', '/auth/v1/logout', token=session['access_token']), 204)
    stack.expect(group, 'after sign-out, Auth refuses the session', stack.call(
        'GET', '/auth/v1/user', token=session['access_token']), 403, 'session_not_found')
    stack.expect(group, 'after sign-out, the refresh token is refused', stack.call(
        'POST', '/auth/v1/token?grant_type=refresh_token',
        {'refresh_token': session['refresh_token']}), 400, 'refresh_token_not_found')

    stack.expect(group, 'password reset sends an email', stack.call(
        'POST', '/auth/v1/recover', {'email': user['email']}), 200)
    query = urllib.parse.quote(f'to:{user["email"]}')
    found = False
    for _ in range(20):
        try:
            with urllib.request.urlopen(f'{stack.status["MAILPIT_URL"]}/api/v1/search?query={query}', timeout=10) as response:
                found = json.load(response).get('messages_count', 0) > 0
        except (urllib.error.URLError, ValueError):
            found = False
        if found:
            break
        time.sleep(0.5)
    stack.check(group, 'the reset email reaches the mailbox', found)
    return user


def storage(stack: Stack, owner: dict, other: dict) -> None:
    group = 'storage'
    buckets = stack.sql('SELECT coalesce(string_agg(id, \',\' ORDER BY id), \'\') FROM storage.buckets').split(',')
    tested = {'vocab-audio'}
    stack.check(group, 'every bucket has a test', set(buckets) == tested,
                f'buckets {sorted(buckets)}, tested {sorted(tested)}')
    service = stack.status['SERVICE_ROLE_KEY']
    owner_id = claims_of(owner['access_token'])['sub']
    path = f'users/{owner_id}/b4-{uuid.uuid4().hex[:8]}.mp3'
    mp3 = b'\xff\xfb\x90\x00' + b'\x00' * 413
    stack.expect(group, 'vocab-audio: the service role uploads', stack.call(
        'POST', f'/storage/v1/object/vocab-audio/{path}', token=service, apikey=service,
        raw=mp3, content_type='audio/mpeg'), 200)
    stack.expect(group, "vocab-audio: the owner reads a file of their own folder", stack.call(
        'GET', f'/storage/v1/object/authenticated/vocab-audio/{path}', token=owner['access_token']), 200)
    stack.expect(group, "vocab-audio: another user cannot read it", stack.call(
        'GET', f'/storage/v1/object/authenticated/vocab-audio/{path}', token=other['access_token']), 400,
        'not_found')
    stack.expect(group, 'vocab-audio: an anonymous client cannot read it', stack.call(
        'GET', f'/storage/v1/object/authenticated/vocab-audio/{path}', token=stack.anon), 400, 'not_found')
    stack.expect(group, 'vocab-audio: a user cannot upload, even to their own folder', stack.call(
        'POST', f'/storage/v1/object/vocab-audio/users/{owner_id}/b4-own.mp3', token=owner['access_token'],
        raw=mp3, content_type='audio/mpeg'), 400, 'row-level security')
    stack.expect(group, 'vocab-audio: a user cannot delete the file', stack.call(
        'DELETE', f'/storage/v1/object/vocab-audio/{path}', token=owner['access_token']), 400, 'AccessDenied')
    stack.check(group, 'vocab-audio: the file is still there after the refused delete', stack.sql(
        f"SELECT count(*) FROM storage.objects WHERE bucket_id = 'vocab-audio' AND name = '{path}'") == '1')
    # storage.buckets itself (S2a left it to this lot): clients neither list nor create buckets.
    stack.expect(group, 'storage.buckets: a user lists no bucket', stack.call(
        'GET', '/storage/v1/bucket', token=owner['access_token']), 200, '[]')
    stack.expect(group, 'storage.buckets: a user cannot create a bucket', stack.call(
        'POST', '/storage/v1/bucket', {'id': 'b4-probe', 'name': 'b4-probe'},
        token=owner['access_token']), 400, 'row-level security')
    stack.expect(group, 'storage.buckets: the service role sees vocab-audio as private', stack.call(
        'GET', '/storage/v1/bucket/vocab-audio', token=service, apikey=service), 200, '"public":false')


def edge_functions(stack: Stack, user: dict) -> None:
    group = 'edge'
    manifest = json.loads((ROOT / 'supabase/functions/deployable-functions.json').read_text(encoding='utf-8'))
    user_id = claims_of(user['access_token'])['sub']
    # A full quota stops each provider-backed request right after authentication.
    for metric in QUOTA_METRICS:
        stack.sql(
            'INSERT INTO public.provider_quota_buckets(user_id, metric, window_start, calls) '
            f"SELECT '{user_id}', '{metric}', d, 1000000 FROM (VALUES "
            "(date_trunc('day', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC'), "
            "(date_trunc('day', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC' + interval '1 day')) w(d) "
            'ON CONFLICT (user_id, metric, window_start) DO UPDATE SET calls = EXCLUDED.calls')
    speech = {'audio_base64': silent_wav(), 'language': 'fr'}
    cases = {
        # name: (body, user outcome, its text, the function's own refusal of the public key)
        'audio-provision': ({'variant_id': str(uuid.uuid4())}, 404, 'Variant not found', 'Invalid session'),
        # Retired: the same 410 for every caller that the gateway lets through.
        'elevenlabs-proxy': ({}, 410, 'Endpoint retired', None),
        'elevenlabs-stt-proxy': (speech, 429, 'Speech limit reached', 'Speech service unavailable'),
        'generate-grammar-exercises': ({'target_rule': 'b4', 'words': [{'word': 'chat', 'category': 'noun'}],
                                        'target_language': 'fr'}, 429, 'daily_generation_limit_reached',
                                       'service_unavailable'),
        'vocab-assistant': ({'mode': 'translate', 'sourceLang': 'fr', 'targetLang': 'ko', 'word': 'chat'},
                            429, 'Daily assistant limit reached', 'Assistant unavailable'),
        'whisper-proxy': (speech, 429, 'Speech limit reached', 'Speech service unavailable'),
    }
    stack.check(group, 'every deployable function has a test', set(manifest) == set(cases) | {'seed-audio-publish'},
                f'manifest {sorted(manifest)}, tested {sorted(cases)} + seed-audio-publish')
    for name, (body, status, text, refusal) in cases.items():
        path = f'/functions/v1/{name}'
        stack.expect(group, f'{name}: accepted with a user token', stack.call(
            'POST', path, body, token=user['access_token']), status, text)
        stack.expect(group, f'{name}: refused by the gateway without a token', stack.call(
            'POST', path, body, apikey=False), 401, 'UNAUTHORIZED_NO_AUTH_HEADER')
        # The publishable key passes the gateway alone: the function must refuse it.
        publishable = stack.call('POST', path, body, apikey=stack.status['PUBLISHABLE_KEY'])
        if refusal is None:
            stack.expect(group, f'{name}: still retired with only the publishable key', publishable, 410, text)
        else:
            stack.expect(group, f'{name}: refused with only the publishable key', publishable, 401,
                         'Authentication required' if name == 'audio-provision' else refusal)
        if refusal is not None:
            stack.expect(group, f'{name}: refused with only the public key', stack.call(
                'POST', path, body, token=stack.anon), 401, refusal)

    # Server-key endpoint: an empty batch stops at validation, after authentication.
    path = '/functions/v1/seed-audio-publish'
    service, secret = stack.status['SERVICE_ROLE_KEY'], stack.status['SECRET_KEY']
    stack.expect(group, 'seed-audio-publish: accepted with the service-role JWT', stack.call(
        'POST', path, {'items': []}, token=service), 400, 'items must contain')
    stack.expect(group, 'seed-audio-publish: accepted with the secret API key', stack.call(
        'POST', path, {'items': []}, apikey=secret), 400, 'items must contain')
    stack.expect(group, 'seed-audio-publish: refused with a user token', stack.call(
        'POST', path, {'items': []}, token=user['access_token']), 403, 'Forbidden')
    stack.expect(group, 'seed-audio-publish: refused with only the public key', stack.call(
        'POST', path, {'items': []}, token=stack.anon), 403, 'Forbidden')
    stack.expect(group, 'seed-audio-publish: refused with only the publishable key', stack.call(
        'POST', path, {'items': []}, apikey=stack.status['PUBLISHABLE_KEY']), 403, 'Forbidden')
    stack.expect(group, 'seed-audio-publish: refused without a credential', stack.call(
        'POST', path, {'items': []}, apikey=False), 403, 'Forbidden')


def sensitive_rules(stack: Stack, owner: dict, other: dict) -> None:
    """B3 rules on another user's data, replayed through PostgREST."""
    group = 'rest'
    owner_id = claims_of(owner['access_token'])['sub']
    list_id, concept_id, variant_id = (str(uuid.uuid4()) for _ in range(3))
    stack.sql(
        'BEGIN; '
        f"INSERT INTO public.vocabulary_lists(id, owner_id, name, visibility) VALUES ('{list_id}', '{owner_id}', 'B4 private', 'private'); "
        f"INSERT INTO public.concepts(id, owner_id, list_id) VALUES ('{concept_id}', '{owner_id}', '{list_id}'); "
        f"INSERT INTO public.word_variants(id, owner_id, concept_id, word, lang_code) VALUES ('{variant_id}', '{owner_id}', '{concept_id}', 'chat', 'fr'); "
        'INSERT INTO public.variant_progress(user_id, variant_owner_id, variant_id, direction) '
        f"VALUES ('{owner_id}', '{owner_id}', '{variant_id}', 'fr>ko'); COMMIT;")
    lists = f'/rest/v1/vocabulary_lists?id=eq.{list_id}&select=id,name'
    stack.expect(group, 'vocabulary_lists: the owner reads their private list', stack.call(
        'GET', lists, token=owner['access_token']), 200, list_id)
    stack.expect(group, "vocabulary_lists: another user does not see it", stack.call(
        'GET', lists, token=other['access_token']), 200, '[]')
    stack.expect(group, 'vocabulary_lists: an anonymous client cannot read lists', stack.call(
        'GET', lists, token=stack.anon), 401, '42501')
    stack.expect(group, "vocabulary_lists: another user's update reaches no row", stack.call(
        'PATCH', lists, {'name': 'taken'}, token=other['access_token'],
        headers={'Prefer': 'return=representation'}), 200, '[]')
    # Clients only soft-delete (is_deleted): no client role may DELETE a list.
    stack.expect(group, 'vocabulary_lists: a user cannot delete a list', stack.call(
        'DELETE', lists, token=other['access_token']), 403, '42501')
    stack.check(group, 'vocabulary_lists: the list is unchanged', stack.sql(
        f"SELECT name || ':' || is_deleted FROM public.vocabulary_lists WHERE id = '{list_id}'") == 'B4 private:false')
    progress = f'/rest/v1/variant_progress?variant_id=eq.{variant_id}&select=id'
    stack.expect(group, 'variant_progress: the owner reads their progress', stack.call(
        'GET', progress, token=owner['access_token']), 200, '"id"')
    stack.expect(group, "variant_progress: another user does not see it", stack.call(
        'GET', progress, token=other['access_token']), 200, '[]')
    stack.expect(group, 'provider_quota_buckets: a user cannot read quotas', stack.call(
        'GET', '/rest/v1/provider_quota_buckets?select=calls', token=owner['access_token']), 403, '42501')
    stack.expect(group, 'consume_provider_quota: a user cannot spend a quota', stack.call(
        'POST', '/rest/v1/rpc/consume_provider_quota', {'p_user_id': owner_id, 'p_metric': 'translate'},
        token=owner['access_token']), 403, '42501')


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(__doc__)
        return 2
    status = json.loads((Path(argv[1]) / 'status.json').read_text(encoding='utf-8'))
    hosts = {urllib.parse.urlsplit(status[key]).hostname for key in ('API_URL', 'DB_URL', 'MAILPIT_URL')}
    if not hosts <= LOCAL_HOSTS:
        print(f'Refusing a stack that is not local: {sorted(hosts)}')
        return 1
    stack = Stack(status)
    try:
        accounts(stack)
        owner, other = stack.sign_up('owner'), stack.sign_up('other')
        stack.check('setup', 'two more accounts sign up', bool(owner.get('access_token') and other.get('access_token')),
                    f'got {owner["status"]} and {other["status"]}')
        if owner.get('access_token') and other.get('access_token'):
            storage(stack, owner, other)
            edge_functions(stack, owner)
            sensitive_rules(stack, owner, other)
    except Exception as error:  # noqa: BLE001 - the summary must still be written
        stack.check('run', 'the test ran to its end', False, f'{type(error).__name__}: {error}')
    return report(stack)


def report(stack: Stack) -> int:
    failures = [r for r in stack.results if not r[2]]
    lines = ['### Local Supabase (B4)', '', '| Group | Case | Result |', '|---|---|---|']
    lines += [f'| {g} | {c} | {"✅" if ok else "❌ " + d} |' for g, c, ok, d in stack.results]
    lines += ['', f'{len(stack.results) - len(failures)}/{len(stack.results)} cases pass.']
    summary = '\n'.join(lines) + '\n'
    print(summary)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as out:
            out.write(summary)
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
