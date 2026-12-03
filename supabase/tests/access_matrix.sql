-- Disposable database only, after every production migration.
-- List B3: each (table, operation, profile) has an expected outcome, allowed
-- or refused, and this file checks all of them against the real grants, RLS
-- policies and triggers.
--
-- Profiles: anon (no session), other (a signed-in user who owns nothing
-- here), owner (the user the row belongs to) and service (service_role).
-- Rows: select, update and delete target an existing row of user O. Insert
-- adds a new row of user N (of user P, who has no profile yet, for the
-- profile targets), so "owner" is O for the first three operations and N
-- (or P) for insert; "other" stays X. A shared table (published audio, leases)
-- has no owner: "owner" is still a signed-in user. A friend's access (lists
-- shared with friends, the challenged side of a challenge) is checked by
-- friendship_consent.sql and challenge_list_boundaries.sql, not here.
-- Outcome: allowed when the statement succeeds and reaches the row (select
-- sees it, update or delete changes it, insert succeeds); refused otherwise
-- (permission error, RLS check, trigger, or zero rows).
-- Every attempt runs in its own subtransaction and is rolled back.
BEGIN;
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('a0000000-0000-4000-8000-000000000001','matrix_owner@example.invalid','{"username":"matrix_owner"}'),
 ('a0000000-0000-4000-8000-000000000002','matrix_new@example.invalid','{"username":"matrix_new"}'),
 ('a0000000-0000-4000-8000-000000000003','matrix_other@example.invalid','{"username":"matrix_other"}'),
 ('a0000000-0000-4000-8000-000000000004','matrix_friend@example.invalid','{"username":"matrix_friend"}'),
 ('a0000000-0000-4000-8000-000000000005','matrix_signup@example.invalid','{"username":"matrix_signup"}');
-- P creates its own profile in the profile insert attempts.
DELETE FROM public.profiles WHERE id='a0000000-0000-4000-8000-000000000005';

INSERT INTO public.vocabulary_lists(id,owner_id,name,visibility) VALUES
 ('a0000000-0000-4000-8000-000000000011','a0000000-0000-4000-8000-000000000001','Owner private','private'),
 ('a0000000-0000-4000-8000-000000000012','a0000000-0000-4000-8000-000000000002','New parent','private'),
 ('a0000000-0000-4000-8000-000000000014','a0000000-0000-4000-8000-000000000001','Challenged','private');
INSERT INTO public.concepts(id,owner_id,list_id) VALUES
 ('a0000000-0000-4000-8000-000000000021','a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000011'),
 ('a0000000-0000-4000-8000-000000000022','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000012');
INSERT INTO public.word_variants(id,owner_id,concept_id,word,lang_code) VALUES
 ('a0000000-0000-4000-8000-000000000031','a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000021','owner','fr'),
 ('a0000000-0000-4000-8000-000000000032','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000022','parent','fr');
INSERT INTO public.variant_progress(id,user_id,variant_owner_id,variant_id,direction) VALUES
 ('a0000000-0000-4000-8000-000000000041','a0000000-0000-4000-8000-000000000001',
  'a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000031','fr>ko');
INSERT INTO public.review_events(id,user_id,variant_id,direction,mode,correct,rating) VALUES
 ('a0000000-0000-4000-8000-000000000051','a0000000-0000-4000-8000-000000000001',
  'a0000000-0000-4000-8000-000000000031','fr>ko','typing',true,'good');
INSERT INTO public.challenges(id,list_id,list_owner_id,challenger_id,challenged_id) VALUES
 ('a0000000-0000-4000-8000-000000000061','a0000000-0000-4000-8000-000000000014',
  'a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000001',
  'a0000000-0000-4000-8000-000000000004');
INSERT INTO public.leaderboard_entries(id,user_id,period) VALUES
 ('a0000000-0000-4000-8000-000000000071','a0000000-0000-4000-8000-000000000001','weekly');
INSERT INTO public.notifications(id,user_id,type) VALUES
 ('a0000000-0000-4000-8000-000000000081','a0000000-0000-4000-8000-000000000001','fixture');
INSERT INTO public.subscriptions(id,user_id,tier,status) VALUES
 ('a0000000-0000-4000-8000-000000000091','a0000000-0000-4000-8000-000000000001','free','active');
INSERT INTO public.friend_requests(id,from_user_id,to_user_id) VALUES
 ('a0000000-0000-4000-8000-0000000000a1','a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000004');
INSERT INTO public.friendships(id,user_a_id,user_b_id,consent_verified) VALUES
 ('a0000000-0000-4000-8000-0000000000b1','a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000004',true);
INSERT INTO public.provider_quota_buckets(user_id,metric,window_start) VALUES
 ('a0000000-0000-4000-8000-000000000001','translate','2026-01-01T00:00:00Z');
INSERT INTO public.provider_speech_leases(user_id,token,expires_at) VALUES
 ('a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-0000000000c1','2999-01-01T00:00:00Z');
INSERT INTO public.audio_generation_leases(path,token,expires_at) VALUES
 ('users/a0000000-0000-4000-8000-000000000001/v/lease.mp3','a0000000-0000-4000-8000-0000000000c2','2999-01-01T00:00:00Z');
INSERT INTO storage.objects(id,bucket_id,name,version) VALUES
 ('a0000000-0000-4000-8000-0000000000d1','vocab-audio','users/a0000000-0000-4000-8000-000000000001/private.mp3','v1'),
 ('a0000000-0000-4000-8000-0000000000d2','vocab-audio','seed/v1/fr/matrix.mp3','v1');
INSERT INTO public.published_audio_assets(path,storage_id,storage_version) VALUES
 ('seed/v1/fr/matrix.mp3','a0000000-0000-4000-8000-0000000000d2','v1');
-- One row in each private table, so that a refused read or write there is a
-- real refusal and not an empty table (checked below).
INSERT INTO e2e_private.accounts(user_id,username) VALUES
 ('a0000000-0000-4000-8000-000000000001','matrix_owner');
INSERT INTO study_private.streak_ranges(user_id,first_day,last_day) VALUES
 ('a0000000-0000-4000-8000-000000000001','2026-01-01','2026-01-02');
INSERT INTO vocabulary_private.applied_writes(owner_id,relation,row_key,writer,sequence) VALUES
 ('a0000000-0000-4000-8000-000000000001','vocabulary_lists','a0000000-0000-4000-8000-000000000011',
  'a0000000-0000-4000-8000-0000000000e1',1);
INSERT INTO vocabulary_private.seed_audio_upload_receipts(path,token) VALUES
 ('seed/v1/fr/matrix.mp3','a0000000-0000-4000-8000-0000000000e2');

-- One row per target: the statement of each operation. The key of each
-- statement names user O's row; each insert names a new row of user N.
CREATE TEMP TABLE matrix_target(target text PRIMARY KEY, op_select text,
  op_insert text, op_update text, op_delete text);
INSERT INTO matrix_target VALUES
 ('public.profiles',
  $q$SELECT 1 FROM public.profiles WHERE id='a0000000-0000-4000-8000-000000000001'$q$,
  $q$INSERT INTO public.profiles(id,username) VALUES ('a0000000-0000-4000-8000-000000000005','matrix_signup')$q$,
  $q$UPDATE public.profiles SET bio='edited' WHERE id='a0000000-0000-4000-8000-000000000001'$q$,
  $q$DELETE FROM public.profiles WHERE id='a0000000-0000-4000-8000-000000000001'$q$),
 -- The subscription fields of the profile, apart: release triage M01.
 ('public.profiles (subscription fields)',
  $q$SELECT 1 FROM public.profiles WHERE id='a0000000-0000-4000-8000-000000000001' AND subscription_type IS NOT NULL$q$,
  $q$INSERT INTO public.profiles(id,username,subscription_type,is_premium) VALUES ('a0000000-0000-4000-8000-000000000005','matrix_signup','premium',true)$q$,
  $q$UPDATE public.profiles SET subscription_type='premium', is_premium=true WHERE id='a0000000-0000-4000-8000-000000000001'$q$,
  $q$DELETE FROM public.profiles WHERE id='a0000000-0000-4000-8000-000000000001'$q$),
 ('public.vocabulary_lists',
  $q$SELECT 1 FROM public.vocabulary_lists WHERE id='a0000000-0000-4000-8000-000000000011'$q$,
  $q$INSERT INTO public.vocabulary_lists(id,owner_id,name,sync_write_protocol) VALUES ('a0000000-0000-4000-8000-000000000013','a0000000-0000-4000-8000-000000000002','New',16)$q$,
  $q$UPDATE public.vocabulary_lists SET name='Edited' WHERE id='a0000000-0000-4000-8000-000000000011'$q$,
  $q$DELETE FROM public.vocabulary_lists WHERE id='a0000000-0000-4000-8000-000000000011'$q$),
 ('public.concepts',
  $q$SELECT 1 FROM public.concepts WHERE id='a0000000-0000-4000-8000-000000000021'$q$,
  $q$INSERT INTO public.concepts(id,owner_id,list_id,sync_write_protocol) VALUES ('a0000000-0000-4000-8000-000000000023','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000012',16)$q$,
  $q$UPDATE public.concepts SET notes='edited' WHERE id='a0000000-0000-4000-8000-000000000021'$q$,
  $q$DELETE FROM public.concepts WHERE id='a0000000-0000-4000-8000-000000000021'$q$),
 ('public.word_variants',
  $q$SELECT 1 FROM public.word_variants WHERE id='a0000000-0000-4000-8000-000000000031'$q$,
  $q$INSERT INTO public.word_variants(id,owner_id,concept_id,word,lang_code,sync_write_protocol) VALUES ('a0000000-0000-4000-8000-000000000033','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000022','nouveau','fr',16)$q$,
  $q$UPDATE public.word_variants SET word='edited' WHERE id='a0000000-0000-4000-8000-000000000031'$q$,
  $q$DELETE FROM public.word_variants WHERE id='a0000000-0000-4000-8000-000000000031'$q$),
 ('public.variant_progress',
  $q$SELECT 1 FROM public.variant_progress WHERE id='a0000000-0000-4000-8000-000000000041'$q$,
  $q$INSERT INTO public.variant_progress(id,user_id,variant_owner_id,variant_id,direction,sync_write_protocol) VALUES ('a0000000-0000-4000-8000-000000000042','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000032','fr>ko',16)$q$,
  $q$UPDATE public.variant_progress SET reps=reps+1 WHERE id='a0000000-0000-4000-8000-000000000041'$q$,
  $q$DELETE FROM public.variant_progress WHERE id='a0000000-0000-4000-8000-000000000041'$q$),
 ('public.review_events',
  $q$SELECT 1 FROM public.review_events WHERE id='a0000000-0000-4000-8000-000000000051'$q$,
  $q$INSERT INTO public.review_events(id,user_id,variant_id,direction,mode,correct,rating,sync_write_protocol) VALUES ('a0000000-0000-4000-8000-000000000052','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000032','fr>ko','typing',true,'good',16)$q$,
  $q$UPDATE public.review_events SET rating='easy' WHERE id='a0000000-0000-4000-8000-000000000051'$q$,
  $q$DELETE FROM public.review_events WHERE id='a0000000-0000-4000-8000-000000000051'$q$),
 ('public.challenges',
  $q$SELECT 1 FROM public.challenges WHERE id='a0000000-0000-4000-8000-000000000061'$q$,
  $q$INSERT INTO public.challenges(id,list_id,list_owner_id,challenger_id,challenged_id) VALUES ('a0000000-0000-4000-8000-000000000062','a0000000-0000-4000-8000-000000000012','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000004')$q$,
  $q$UPDATE public.challenges SET challenger_score=1 WHERE id='a0000000-0000-4000-8000-000000000061'$q$,
  $q$DELETE FROM public.challenges WHERE id='a0000000-0000-4000-8000-000000000061'$q$),
 ('public.leaderboard_entries',
  $q$SELECT 1 FROM public.leaderboard_entries WHERE id='a0000000-0000-4000-8000-000000000071'$q$,
  $q$INSERT INTO public.leaderboard_entries(id,user_id,period) VALUES ('a0000000-0000-4000-8000-000000000072','a0000000-0000-4000-8000-000000000002','weekly')$q$,
  $q$UPDATE public.leaderboard_entries SET score=score+1 WHERE id='a0000000-0000-4000-8000-000000000071'$q$,
  $q$DELETE FROM public.leaderboard_entries WHERE id='a0000000-0000-4000-8000-000000000071'$q$),
 ('public.notifications',
  $q$SELECT 1 FROM public.notifications WHERE id='a0000000-0000-4000-8000-000000000081'$q$,
  $q$INSERT INTO public.notifications(id,user_id,type) VALUES ('a0000000-0000-4000-8000-000000000082','a0000000-0000-4000-8000-000000000002','fixture')$q$,
  $q$UPDATE public.notifications SET is_read=true WHERE id='a0000000-0000-4000-8000-000000000081'$q$,
  $q$DELETE FROM public.notifications WHERE id='a0000000-0000-4000-8000-000000000081'$q$),
 ('public.subscriptions',
  $q$SELECT 1 FROM public.subscriptions WHERE id='a0000000-0000-4000-8000-000000000091'$q$,
  $q$INSERT INTO public.subscriptions(id,user_id,tier,status) VALUES ('a0000000-0000-4000-8000-000000000092','a0000000-0000-4000-8000-000000000002','premium','active')$q$,
  $q$UPDATE public.subscriptions SET tier='premium' WHERE id='a0000000-0000-4000-8000-000000000091'$q$,
  $q$DELETE FROM public.subscriptions WHERE id='a0000000-0000-4000-8000-000000000091'$q$),
 ('public.friend_requests',
  $q$SELECT 1 FROM public.friend_requests WHERE id='a0000000-0000-4000-8000-0000000000a1'$q$,
  $q$INSERT INTO public.friend_requests(id,from_user_id,to_user_id) VALUES ('a0000000-0000-4000-8000-0000000000a2','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000004')$q$,
  $q$UPDATE public.friend_requests SET status='accepted' WHERE id='a0000000-0000-4000-8000-0000000000a1'$q$,
  $q$DELETE FROM public.friend_requests WHERE id='a0000000-0000-4000-8000-0000000000a1'$q$),
 ('public.friendships',
  $q$SELECT 1 FROM public.friendships WHERE id='a0000000-0000-4000-8000-0000000000b1'$q$,
  $q$INSERT INTO public.friendships(id,user_a_id,user_b_id,consent_verified) VALUES ('a0000000-0000-4000-8000-0000000000b2','a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000004',true)$q$,
  $q$UPDATE public.friendships SET consent_verified=true WHERE id='a0000000-0000-4000-8000-0000000000b1'$q$,
  $q$DELETE FROM public.friendships WHERE id='a0000000-0000-4000-8000-0000000000b1'$q$),
 ('public.provider_quota_buckets',
  $q$SELECT 1 FROM public.provider_quota_buckets WHERE user_id='a0000000-0000-4000-8000-000000000001'$q$,
  $q$INSERT INTO public.provider_quota_buckets(user_id,metric,window_start) VALUES ('a0000000-0000-4000-8000-000000000002','translate','2026-01-01T00:00:00Z')$q$,
  $q$UPDATE public.provider_quota_buckets SET calls=0 WHERE user_id='a0000000-0000-4000-8000-000000000001'$q$,
  $q$DELETE FROM public.provider_quota_buckets WHERE user_id='a0000000-0000-4000-8000-000000000001'$q$),
 ('public.provider_speech_leases',
  $q$SELECT 1 FROM public.provider_speech_leases WHERE user_id='a0000000-0000-4000-8000-000000000001'$q$,
  $q$INSERT INTO public.provider_speech_leases(user_id,token,expires_at) VALUES ('a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-0000000000c3','2999-01-01T00:00:00Z')$q$,
  $q$UPDATE public.provider_speech_leases SET expires_at=now() WHERE user_id='a0000000-0000-4000-8000-000000000001'$q$,
  $q$DELETE FROM public.provider_speech_leases WHERE user_id='a0000000-0000-4000-8000-000000000001'$q$),
 ('public.audio_generation_leases',
  $q$SELECT 1 FROM public.audio_generation_leases WHERE token='a0000000-0000-4000-8000-0000000000c2'$q$,
  $q$INSERT INTO public.audio_generation_leases(path,token,expires_at) VALUES ('users/a0000000-0000-4000-8000-000000000002/v/lease.mp3','a0000000-0000-4000-8000-0000000000c4','2999-01-01T00:00:00Z')$q$,
  $q$UPDATE public.audio_generation_leases SET expires_at=now() WHERE token='a0000000-0000-4000-8000-0000000000c2'$q$,
  $q$DELETE FROM public.audio_generation_leases WHERE token='a0000000-0000-4000-8000-0000000000c2'$q$),
 ('public.published_audio_assets',
  $q$SELECT 1 FROM public.published_audio_assets WHERE path='seed/v1/fr/matrix.mp3'$q$,
  $q$INSERT INTO public.published_audio_assets(path) VALUES ('seed/v1/fr/matrix-new.mp3')$q$,
  $q$UPDATE public.published_audio_assets SET storage_version='v2' WHERE path='seed/v1/fr/matrix.mp3'$q$,
  $q$DELETE FROM public.published_audio_assets WHERE path='seed/v1/fr/matrix.mp3'$q$),
 ('storage.objects (private user audio)',
  $q$SELECT 1 FROM storage.objects WHERE id='a0000000-0000-4000-8000-0000000000d1'$q$,
  $q$INSERT INTO storage.objects(bucket_id,name) VALUES ('vocab-audio','users/a0000000-0000-4000-8000-000000000002/new.mp3')$q$,
  $q$UPDATE storage.objects SET version='v2' WHERE id='a0000000-0000-4000-8000-0000000000d1'$q$,
  $q$DELETE FROM storage.objects WHERE id='a0000000-0000-4000-8000-0000000000d1'$q$),
 ('storage.objects (published seed audio)',
  $q$SELECT 1 FROM storage.objects WHERE id='a0000000-0000-4000-8000-0000000000d2'$q$,
  $q$INSERT INTO storage.objects(bucket_id,name) VALUES ('vocab-audio','seed/v1/fr/matrix-new.mp3')$q$,
  $q$UPDATE storage.objects SET version='v2' WHERE id='a0000000-0000-4000-8000-0000000000d2'$q$,
  $q$DELETE FROM storage.objects WHERE id='a0000000-0000-4000-8000-0000000000d2'$q$),
 -- Private schemas: no API role has USAGE, so the statements need no key.
 ('e2e_private.accounts',
  'SELECT 1 FROM e2e_private.accounts', 'INSERT INTO e2e_private.accounts DEFAULT VALUES',
  'UPDATE e2e_private.accounts SET user_id=user_id', 'DELETE FROM e2e_private.accounts'),
 ('study_private.streak_ranges',
  'SELECT 1 FROM study_private.streak_ranges', 'INSERT INTO study_private.streak_ranges DEFAULT VALUES',
  'UPDATE study_private.streak_ranges SET user_id=user_id', 'DELETE FROM study_private.streak_ranges'),
 ('vocabulary_private.applied_writes',
  'SELECT 1 FROM vocabulary_private.applied_writes', 'INSERT INTO vocabulary_private.applied_writes DEFAULT VALUES',
  'UPDATE vocabulary_private.applied_writes SET writer=writer', 'DELETE FROM vocabulary_private.applied_writes'),
 ('vocabulary_private.pull_changes',
  'SELECT 1 FROM vocabulary_private.pull_changes', 'INSERT INTO vocabulary_private.pull_changes DEFAULT VALUES',
  'UPDATE vocabulary_private.pull_changes SET owner_id=owner_id', 'DELETE FROM vocabulary_private.pull_changes'),
 ('vocabulary_private.pull_watermarks',
  'SELECT 1 FROM vocabulary_private.pull_watermarks', 'INSERT INTO vocabulary_private.pull_watermarks DEFAULT VALUES',
  'UPDATE vocabulary_private.pull_watermarks SET owner_id=owner_id', 'DELETE FROM vocabulary_private.pull_watermarks'),
 ('vocabulary_private.seed_audio_upload_receipts',
  'SELECT 1 FROM vocabulary_private.seed_audio_upload_receipts', 'INSERT INTO vocabulary_private.seed_audio_upload_receipts DEFAULT VALUES',
  'UPDATE vocabulary_private.seed_audio_upload_receipts SET path=path', 'DELETE FROM vocabulary_private.seed_audio_upload_receipts'),
 ('vocabulary_private.current_vocab_audio_objects',
  'SELECT 1 FROM vocabulary_private.current_vocab_audio_objects', 'INSERT INTO vocabulary_private.current_vocab_audio_objects DEFAULT VALUES',
  'UPDATE vocabulary_private.current_vocab_audio_objects SET name=name', 'DELETE FROM vocabulary_private.current_vocab_audio_objects'),
 ('vocabulary_private.vocabulary_identities',
  'SELECT 1 FROM vocabulary_private.vocabulary_identities', 'INSERT INTO vocabulary_private.vocabulary_identities DEFAULT VALUES',
  'UPDATE vocabulary_private.vocabulary_identities SET owner_id=owner_id', 'DELETE FROM vocabulary_private.vocabulary_identities');

-- Every table and view outside the system schemas and Supabase's auth
-- schema is in the matrix, except storage.buckets, which belongs to
-- Supabase (imitated by the bootstrap).
DO $$
DECLARE missing text;
BEGIN
  SELECT string_agg(n.nspname || '.' || c.relname, ', ') INTO missing
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r','p','v','m','f')
    AND n.nspname NOT IN ('auth','information_schema')
    AND n.nspname NOT LIKE 'pg\_%'
    AND (n.nspname, c.relname) <> ('storage','buckets')
    AND NOT EXISTS (SELECT 1 FROM matrix_target t
      WHERE split_part(t.target, ' ', 1) = n.nspname || '.' || c.relname);
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'Relations missing from the access matrix: %', missing;
  END IF;
END $$;

-- Every select statement reaches a row as the table owner, so no refused
-- cell can come from an empty table or a missing fixture row.
DO $$
DECLARE t record; found bigint; empty text;
BEGIN
  FOR t IN SELECT * FROM matrix_target ORDER BY target LOOP
    EXECUTE format('SELECT count(*) FROM (%s) s', t.op_select) INTO found;
    IF found = 0 THEN empty := concat_ws(', ', empty, t.target); END IF;
  END LOOP;
  IF empty IS NOT NULL THEN
    RAISE EXCEPTION 'Access matrix targets without a fixture row: %', empty;
  END IF;
END $$;

-- Expected outcome of each (target, operation): profiles in the order
-- anon, other, owner, service; A = allowed, R = refused.
CREATE TEMP TABLE matrix_expected(target text, op text, outcomes text,
  PRIMARY KEY (target, op));
INSERT INTO matrix_expected VALUES
 ('public.profiles','select','AAAA'), -- current behaviour; public profile fields are an open decision (release triage)
 ('public.profiles','insert','RRAA'),
 ('public.profiles','update','RRAA'),
 ('public.profiles','delete','RRRA'),
 ('public.profiles (subscription fields)','select','AAAA'),
 ('public.profiles (subscription fields)','insert','RRAA'), -- release triage M01, closed by V2-04
 ('public.profiles (subscription fields)','update','RRAA'), -- release triage M01, closed by V2-04
 ('public.profiles (subscription fields)','delete','RRRA'),
 ('public.vocabulary_lists','select','RRAA'),
 ('public.vocabulary_lists','insert','RRAA'),
 ('public.vocabulary_lists','update','RRAA'),
 ('public.vocabulary_lists','delete','RRRA'), -- clients delete by tombstone (is_deleted), never by DELETE
 ('public.concepts','select','RRAA'),
 ('public.concepts','insert','RRAA'),
 ('public.concepts','update','RRAA'),
 ('public.concepts','delete','RRRA'),
 ('public.word_variants','select','RRAA'),
 ('public.word_variants','insert','RRAA'),
 ('public.word_variants','update','RRAA'),
 ('public.word_variants','delete','RRRA'),
 ('public.variant_progress','select','RRAA'),
 ('public.variant_progress','insert','RRAA'),
 ('public.variant_progress','update','RRAA'),
 ('public.variant_progress','delete','RRAA'),
 ('public.review_events','select','RRAA'),
 ('public.review_events','insert','RRAA'),
 ('public.review_events','update','RRAA'),
 ('public.review_events','delete','RRAA'),
 ('public.challenges','select','RRAA'),
 ('public.challenges','insert','RRAA'),
 ('public.challenges','update','RRAA'),
 ('public.challenges','delete','RRAA'),
 ('public.leaderboard_entries','select','AAAA'), -- current behaviour, see release triage M19
 ('public.leaderboard_entries','insert','RRAA'), -- own score written by the client: release triage M19
 ('public.leaderboard_entries','update','RRAA'),
 ('public.leaderboard_entries','delete','RRAA'),
 ('public.notifications','select','RRAA'),
 ('public.notifications','insert','RRAA'),
 ('public.notifications','update','RRAA'),
 ('public.notifications','delete','RRAA'),
 ('public.subscriptions','select','RRAA'),
 ('public.subscriptions','insert','RRAA'), -- own subscription written by the client: release triage M01, closed by V2-04
 ('public.subscriptions','update','RRAA'),
 ('public.subscriptions','delete','RRAA'),
 ('public.friend_requests','select','RRAA'),
 ('public.friend_requests','insert','RRRA'), -- requests go through RPC functions
 ('public.friend_requests','update','RRRA'),
 ('public.friend_requests','delete','RRRA'),
 ('public.friendships','select','RRAA'),
 ('public.friendships','insert','RRRA'),
 ('public.friendships','update','RRRA'),
 ('public.friendships','delete','RRAA'),
 ('public.provider_quota_buckets','select','RRRA'),
 ('public.provider_quota_buckets','insert','RRRA'),
 ('public.provider_quota_buckets','update','RRRA'),
 ('public.provider_quota_buckets','delete','RRRA'),
 ('public.provider_speech_leases','select','RRRA'),
 ('public.provider_speech_leases','insert','RRRA'),
 ('public.provider_speech_leases','update','RRRA'),
 ('public.provider_speech_leases','delete','RRRA'),
 ('public.audio_generation_leases','select','RRRA'),
 ('public.audio_generation_leases','insert','RRRA'),
 ('public.audio_generation_leases','update','RRRA'),
 ('public.audio_generation_leases','delete','RRRA'),
 ('public.published_audio_assets','select','RAAA'),
 ('public.published_audio_assets','insert','RRRR'), -- only the publisher functions write it
 ('public.published_audio_assets','update','RRRR'),
 ('public.published_audio_assets','delete','RRRR'),
 ('storage.objects (private user audio)','select','RRAA'),
 ('storage.objects (private user audio)','insert','RRRA'),
 ('storage.objects (private user audio)','update','RRRA'),
 ('storage.objects (private user audio)','delete','RRRA'),
 ('storage.objects (published seed audio)','select','RAAA'),
 ('storage.objects (published seed audio)','insert','RRRA'),
 ('storage.objects (published seed audio)','update','RRRA'),
 ('storage.objects (published seed audio)','delete','RRRA'),
 ('e2e_private.accounts','select','RRRR'),
 ('e2e_private.accounts','insert','RRRR'),
 ('e2e_private.accounts','update','RRRR'),
 ('e2e_private.accounts','delete','RRRR'),
 ('study_private.streak_ranges','select','RRRR'),
 ('study_private.streak_ranges','insert','RRRR'),
 ('study_private.streak_ranges','update','RRRR'),
 ('study_private.streak_ranges','delete','RRRR'),
 ('vocabulary_private.applied_writes','select','RRRR'),
 ('vocabulary_private.applied_writes','insert','RRRR'),
 ('vocabulary_private.applied_writes','update','RRRR'),
 ('vocabulary_private.applied_writes','delete','RRRR'),
 ('vocabulary_private.current_vocab_audio_objects','select','RRRR'),
 ('vocabulary_private.current_vocab_audio_objects','insert','RRRR'),
 ('vocabulary_private.current_vocab_audio_objects','update','RRRR'),
 ('vocabulary_private.current_vocab_audio_objects','delete','RRRR'),
 ('vocabulary_private.pull_changes','select','RRRR'),
 ('vocabulary_private.pull_changes','insert','RRRR'),
 ('vocabulary_private.pull_changes','update','RRRR'),
 ('vocabulary_private.pull_changes','delete','RRRR'),
 ('vocabulary_private.pull_watermarks','select','RRRR'),
 ('vocabulary_private.pull_watermarks','insert','RRRR'),
 ('vocabulary_private.pull_watermarks','update','RRRR'),
 ('vocabulary_private.pull_watermarks','delete','RRRR'),
 ('vocabulary_private.seed_audio_upload_receipts','select','RRRR'),
 ('vocabulary_private.seed_audio_upload_receipts','insert','RRRR'),
 ('vocabulary_private.seed_audio_upload_receipts','update','RRRR'),
 ('vocabulary_private.seed_audio_upload_receipts','delete','RRRR'),
 ('vocabulary_private.vocabulary_identities','select','RRRR'),
 ('vocabulary_private.vocabulary_identities','insert','RRRR'),
 ('vocabulary_private.vocabulary_identities','update','RRRR'),
 ('vocabulary_private.vocabulary_identities','delete','RRRR');

-- Filled after each attempt is rolled back, so as the table owner again.
CREATE TEMP TABLE matrix_actual(target text, op text, profile text,
  outcome text);

DO $$
DECLARE
  t record;
  op text;
  statement text;
  profile text;
  changed bigint;
  outcome text;
BEGIN
  FOR t IN SELECT * FROM matrix_target ORDER BY target LOOP
    FOREACH op IN ARRAY ARRAY['select','insert','update','delete'] LOOP
      statement := CASE op WHEN 'select' THEN t.op_select WHEN 'insert' THEN t.op_insert
        WHEN 'update' THEN t.op_update ELSE t.op_delete END;
      FOREACH profile IN ARRAY ARRAY['anon','other','owner','service'] LOOP
        BEGIN
          PERFORM set_config('request.jwt.claim.sub', CASE profile
            WHEN 'other' THEN 'a0000000-0000-4000-8000-000000000003'
            WHEN 'owner' THEN CASE
              WHEN op <> 'insert' THEN 'a0000000-0000-4000-8000-000000000001'
              WHEN t.target LIKE 'public.profiles%' THEN 'a0000000-0000-4000-8000-000000000005'
              ELSE 'a0000000-0000-4000-8000-000000000002' END
            ELSE '' END, true);
          PERFORM set_config('request.method', 'POST', true);
          PERFORM set_config('request.headers', jsonb_build_object(
            'x-ponderin-sync-writer', gen_random_uuid(),
            'x-ponderin-sync-sequence', '1')::text, true);
          EXECUTE format('SET LOCAL ROLE %I', CASE profile WHEN 'anon' THEN 'anon'
            WHEN 'service' THEN 'service_role' ELSE 'authenticated' END);
          EXECUTE statement;
          GET DIAGNOSTICS changed = ROW_COUNT;
          RAISE EXCEPTION USING ERRCODE = 'PX001',
            MESSAGE = CASE WHEN changed > 0 THEN 'A' ELSE 'R' END;
        EXCEPTION
          WHEN SQLSTATE 'PX001' THEN outcome := SQLERRM;
          -- Grants, RLS and the guards that refuse a client write (42501).
          WHEN insufficient_privilege THEN outcome := 'R';
          WHEN OTHERS THEN outcome := 'error ' || SQLSTATE || ': ' || SQLERRM;
        END;
        INSERT INTO matrix_actual VALUES (t.target, op, profile, outcome);
      END LOOP;
    END LOOP;
  END LOOP;
END $$;

-- Each (target, operation) has exactly its four expected outcomes.
DO $$
DECLARE report text;
BEGIN
  SELECT string_agg(format('%s %s: expected %s, got %s%s', coalesce(e.target, a.target),
      coalesce(e.op, a.op), coalesce(e.outcomes, '-'), coalesce(a.outcomes, '-'),
      coalesce(' (' || a.errors || ')', '')), E'\n' ORDER BY coalesce(e.target, a.target),
      coalesce(e.op, a.op)) INTO report
  FROM matrix_expected e
  FULL JOIN (
    SELECT target, op, string_agg(CASE WHEN outcome IN ('A','R') THEN outcome ELSE 'E' END, ''
        ORDER BY array_position(ARRAY['anon','other','owner','service'], profile)) AS outcomes,
      string_agg(CASE WHEN outcome NOT IN ('A','R') THEN profile || ' ' || outcome END, '; ') AS errors
    FROM matrix_actual GROUP BY target, op
  ) a ON a.target = e.target AND a.op = e.op
  WHERE e.outcomes IS DISTINCT FROM a.outcomes;
  IF report IS NOT NULL THEN
    RAISE EXCEPTION E'Access matrix differs from its expected outcomes:\n%', report;
  END IF;
END $$;
ROLLBACK;
