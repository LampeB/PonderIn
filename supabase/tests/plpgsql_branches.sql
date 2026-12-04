-- Disposable database only, after every production migration.
-- Branches of the PL/pgSQL functions that no other suite reaches: refusals,
-- early returns and the owner rebinding of a changed reference. Each case
-- names the branch it proves; tool/check-sql-coverage.py keeps every
-- function at 90 % of its statements or more.
BEGIN;
INSERT INTO auth.users(id,email,raw_user_meta_data,raw_app_meta_data) VALUES
 ('b2000000-0000-4000-8000-000000000001','branches_owner@example.invalid','{"username":"branches_owner"}','{}'),
 ('b2000000-0000-4000-8000-000000000002','branches_friend@example.invalid','{"username":"branches_friend"}','{}'),
 ('b2000000-0000-4000-8000-000000000003','branches_noprofile@example.invalid','{"username":"branches_noprofile"}','{}'),
 ('b2000000-0000-4000-8000-000000000004','branches_e2e@example.invalid','{"username":"branches_e2e"}',
  '{"e2e_managed_by":"vocabkr","e2e_scenario_id":"branches.scenario"}');
DELETE FROM public.profiles WHERE id='b2000000-0000-4000-8000-000000000003';

INSERT INTO public.vocabulary_lists(id,owner_id,name) VALUES
 ('b2000000-0000-4000-8000-000000000011','b2000000-0000-4000-8000-000000000001','First'),
 ('b2000000-0000-4000-8000-000000000013','b2000000-0000-4000-8000-000000000002','Friend list');
INSERT INTO public.concepts(id,owner_id,list_id) VALUES
 ('b2000000-0000-4000-8000-000000000021','b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000011'),
 ('b2000000-0000-4000-8000-000000000023','b2000000-0000-4000-8000-000000000002','b2000000-0000-4000-8000-000000000013');
INSERT INTO public.word_variants(id,owner_id,concept_id,word,lang_code) VALUES
 ('b2000000-0000-4000-8000-000000000031','b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000021','un','fr'),
 ('b2000000-0000-4000-8000-000000000033','b2000000-0000-4000-8000-000000000002','b2000000-0000-4000-8000-000000000023','ami','fr');
INSERT INTO public.variant_progress(id,user_id,variant_owner_id,variant_id,direction) VALUES
 ('b2000000-0000-4000-8000-000000000041','b2000000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000031','fr>ko');
INSERT INTO public.friendships(user_a_id,user_b_id,consent_verified) VALUES
 ('b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000002',true);
INSERT INTO public.challenges(id,list_id,list_owner_id,challenger_id,challenged_id) VALUES
 ('b2000000-0000-4000-8000-000000000051','b2000000-0000-4000-8000-000000000011',
  'b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000002');

-- bind_vocabulary_owner: a variant or list changed to one of another owner
-- drops the old owner and binds the new reference's owner. Only a server
-- write reaches this branch: the trigger skips client roles.
UPDATE public.variant_progress SET variant_id='b2000000-0000-4000-8000-000000000033'
  WHERE id='b2000000-0000-4000-8000-000000000041';
UPDATE public.challenges SET list_id='b2000000-0000-4000-8000-000000000013'
  WHERE id='b2000000-0000-4000-8000-000000000051';
DO $$
BEGIN
  IF (SELECT variant_owner_id FROM public.variant_progress
      WHERE id='b2000000-0000-4000-8000-000000000041') IS DISTINCT FROM 'b2000000-0000-4000-8000-000000000002'
  OR (SELECT list_owner_id FROM public.challenges
      WHERE id='b2000000-0000-4000-8000-000000000051') IS DISTINCT FROM 'b2000000-0000-4000-8000-000000000002' THEN
    RAISE EXCEPTION 'A changed reference was not bound to its owner again';
  END IF;
END $$;

-- send_friend_request: no session, or a request to oneself, is refused; a
-- request to a consenting friend adds nothing.
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub','',true);
  SET LOCAL ROLE authenticated;
  PERFORM public.send_friend_request('b2000000-0000-4000-8000-000000000002');
  RAISE EXCEPTION 'A friend request without a session was accepted';
EXCEPTION WHEN SQLSTATE '42501' THEN
  IF SQLERRM <> 'Friend request unavailable' THEN RAISE; END IF;
END $$;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub','b2000000-0000-4000-8000-000000000001',true);
  SET LOCAL ROLE authenticated;
  PERFORM public.send_friend_request('b2000000-0000-4000-8000-000000000001');
  RAISE EXCEPTION 'A friend request to oneself was accepted';
EXCEPTION WHEN SQLSTATE '42501' THEN
  IF SQLERRM <> 'Friend request unavailable' THEN RAISE; END IF;
END $$;
SELECT set_config('request.jwt.claim.sub','b2000000-0000-4000-8000-000000000001',true);
SET LOCAL ROLE authenticated;
SELECT public.send_friend_request('b2000000-0000-4000-8000-000000000002');
RESET ROLE;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.friend_requests
      WHERE from_user_id='b2000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'A request to a consenting friend was stored';
  END IF;
END $$;

-- respond_friend_request: no session is refused, and so is changing an
-- answer already given.
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub','',true);
  SET LOCAL ROLE authenticated;
  PERFORM public.respond_friend_request(gen_random_uuid(), true);
  RAISE EXCEPTION 'A friend answer without a session was accepted';
EXCEPTION WHEN SQLSTATE '42501' THEN
  IF SQLERRM <> 'Friend request unavailable' THEN RAISE; END IF;
END $$;
INSERT INTO public.friend_requests(id,from_user_id,to_user_id,status,sender_verified) VALUES
 ('b2000000-0000-4000-8000-000000000061','b2000000-0000-4000-8000-000000000004',
  'b2000000-0000-4000-8000-000000000001','accepted',true);
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub','b2000000-0000-4000-8000-000000000001',true);
  SET LOCAL ROLE authenticated;
  PERFORM public.respond_friend_request('b2000000-0000-4000-8000-000000000061', false);
  RAISE EXCEPTION 'An accepted friend request was declined';
EXCEPTION WHEN SQLSTATE '42501' THEN
  IF SQLERRM <> 'Friend request unavailable' THEN RAISE; END IF;
END $$;

-- record_study_day: no date, and an account without profile, are refused.
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub','b2000000-0000-4000-8000-000000000001',true);
  SET LOCAL ROLE authenticated;
  PERFORM public.record_study_day('b2000000-0000-4000-8000-000000000001', NULL);
  RAISE EXCEPTION 'A study day without date was recorded';
EXCEPTION WHEN SQLSTATE '22008' THEN
  IF SQLERRM <> 'Invalid study date' THEN RAISE; END IF;
END $$;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub','b2000000-0000-4000-8000-000000000003',true);
  SET LOCAL ROLE authenticated;
  PERFORM public.record_study_day('b2000000-0000-4000-8000-000000000003', date '2026-12-01');
  RAISE EXCEPTION 'A study day was recorded for an account without profile';
EXCEPTION WHEN SQLSTATE '42501' THEN
  IF SQLERRM <> 'Study day account unavailable' THEN RAISE; END IF;
END $$;

-- consume_provider_quota: no user is refused; the AI and audio metrics stop
-- at their daily limit (the last call allowed, the next one refused).
SET LOCAL ROLE service_role;
DO $$
DECLARE
  metric text;
  daily integer;
  owner uuid := 'b2000000-0000-4000-8000-000000000001';
  today timestamptz := date_trunc('day', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC';
BEGIN
  IF public.consume_provider_quota(NULL, 'translate') <> '{"allowed": false}' THEN
    RAISE EXCEPTION 'A quota without user was granted';
  END IF;
  FOR metric, daily IN SELECT * FROM (VALUES ('suggest',25),('grammar_exercises',20),
      ('audio_provision',500)) AS limits(metric, daily) LOOP
    INSERT INTO public.provider_quota_buckets(user_id,metric,window_start,calls)
      VALUES (owner, metric, today, daily - 1);
    IF (public.consume_provider_quota(owner, metric)->>'allowed')::boolean IS NOT TRUE THEN
      RAISE EXCEPTION 'Call % of % was refused', daily, metric;
    END IF;
    IF (public.consume_provider_quota(owner, metric)->>'allowed')::boolean IS NOT FALSE THEN
      RAISE EXCEPTION 'Call % of % was allowed', daily + 1, metric;
    END IF;
  END LOOP;
END $$;

-- enroll_e2e_account: only a provisioned scenario account is enrolled, and
-- its binding cannot be moved to another scenario or username.
DO $$
BEGIN
  PERFORM public.enroll_e2e_account('b2000000-0000-4000-8000-000000000001','branches.scenario','branches_owner');
  RAISE EXCEPTION 'An account not provisioned for E2E was enrolled';
EXCEPTION WHEN SQLSTATE '42501' THEN
  IF SQLERRM <> 'Only provisioned scenario accounts can be enrolled' THEN RAISE; END IF;
END $$;
SELECT public.enroll_e2e_account('b2000000-0000-4000-8000-000000000004','branches.scenario','branches_e2e');
DO $$
BEGIN
  PERFORM public.enroll_e2e_account('b2000000-0000-4000-8000-000000000004','branches.scenario','renamed');
  RAISE EXCEPTION 'An E2E binding was reassigned';
EXCEPTION WHEN unique_violation THEN
  IF SQLERRM <> 'Account binding cannot be reassigned' THEN RAISE; END IF;
END $$;
RESET ROLE;

-- e2e_private.reset_e2e_account(): an account that is not enrolled is refused.
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub','b2000000-0000-4000-8000-000000000001',true);
  PERFORM e2e_private.reset_e2e_account();
  RAISE EXCEPTION 'An account not enrolled for E2E was reset';
EXCEPTION WHEN SQLSTATE '42501' THEN
  IF SQLERRM <> 'This account is not enrolled for E2E reset' THEN RAISE; END IF;
END $$;

-- vocabulary_purge_ack: nothing purged gives no tombstone; a concept of a
-- purged list carries the list's tombstone too.
INSERT INTO vocabulary_private.vocabulary_identities(owner_id,kind,item_id,parent_id,purged) VALUES
 ('b2000000-0000-4000-8000-000000000001','list','b2000000-0000-4000-8000-000000000019',NULL,true);
SELECT set_config('request.jwt.claim.sub','b2000000-0000-4000-8000-000000000001',true);
SET LOCAL ROLE authenticated;
DO $$
DECLARE owner uuid := 'b2000000-0000-4000-8000-000000000001'; ack jsonb;
BEGIN
  IF public.vocabulary_purge_ack(owner,'list','b2000000-0000-4000-8000-000000000011',NULL) IS NOT NULL
  OR public.vocabulary_purge_ack(owner,'concept','b2000000-0000-4000-8000-000000000021',
       'b2000000-0000-4000-8000-000000000011') IS NOT NULL THEN
    RAISE EXCEPTION 'A row that is not purged got a tombstone';
  END IF;
  ack := public.vocabulary_purge_ack(owner,'concept','b2000000-0000-4000-8000-000000000029',
    'b2000000-0000-4000-8000-000000000019');
  IF ack->'_sync_deleted_list'->>'id' IS DISTINCT FROM 'b2000000-0000-4000-8000-000000000019' THEN
    RAISE EXCEPTION 'A concept of a purged list lost the list tombstone: %', ack;
  END IF;
END $$;
RESET ROLE;

-- fence_vocabulary_identity: the AFTER check refuses a purged identity even
-- when the BEFORE fast path did not see the purge (a concurrent purge, here
-- simulated by disabling the BEFORE trigger).
ALTER TABLE public.vocabulary_lists DISABLE TRIGGER vocabulary_identity_before_insert;
DO $$
BEGIN
  INSERT INTO public.vocabulary_lists(id,owner_id,name) VALUES
   ('b2000000-0000-4000-8000-000000000019','b2000000-0000-4000-8000-000000000001','Purged');
  RAISE EXCEPTION 'A purged list identity was inserted again';
EXCEPTION WHEN SQLSTATE 'PV001' THEN
  IF SQLERRM <> 'Vocabulary identity was physically removed' THEN RAISE; END IF;
END $$;
ALTER TABLE public.vocabulary_lists ENABLE TRIGGER vocabulary_identity_before_insert;

-- Patrol contracts refuse a backend whose gate function is not installed yet.
ALTER FUNCTION public.vocabulary_sync_write_ready() RENAME TO branches_hidden_sync_gate;
ALTER FUNCTION public.vocabulary_purge_catalog_ready() RENAME TO branches_hidden_catalog_gate;
DO $$
BEGIN
  IF e2e_private.e2e_patrol_owner_contract() IS NOT NULL
  OR e2e_private.e2e_patrol_study_contract() IS NOT NULL THEN
    RAISE EXCEPTION 'A Patrol contract ignored a missing gate function';
  END IF;
END $$;
ROLLBACK;
