-- Disposable database only. Run after 007 and with the final Storage policies.
BEGIN;
INSERT INTO storage.buckets(id,name,public) VALUES ('other','other',false);
SET LOCAL ROLE service_role;
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('vocab-audio','users/00000000-0000-0000-0000-000000000001/own.mp3');
DO $$
DECLARE
  seed_path text := 'seed/v1/fr/' || encode(sha256(convert_to('v1|fr|salut', 'UTF8')), 'hex') || '.mp3';
  lease uuid;
BEGIN
  IF to_regprocedure('public.publish_seed_audio_asset(text)') IS NOT NULL THEN
    lease := public.acquire_seed_audio_generation(seed_path);
    IF public.prepare_seed_audio_upload(seed_path, lease) IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Could not prepare the published fixture';
    END IF;
    INSERT INTO storage.objects(bucket_id, name, version, user_metadata)
      VALUES ('vocab-audio', seed_path, gen_random_uuid()::text,
              jsonb_build_object('seed_upload_token', lease));
    IF public.publish_seed_audio_asset(seed_path) IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Could not attest the published fixture';
    END IF;
  ELSE
    INSERT INTO storage.objects(bucket_id, name) VALUES ('vocab-audio', seed_path);
    IF to_regclass('public.published_audio_assets') IS NOT NULL THEN
      INSERT INTO public.published_audio_assets(path) VALUES (seed_path);
    END IF;
  END IF;
END $$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
DO $$ DECLARE actor text; changed integer; BEGIN
  FOREACH actor IN ARRAY ARRAY['anon','authenticated'] LOOP
    EXECUTE format('SET LOCAL ROLE %I', actor);
    BEGIN
      INSERT INTO storage.objects(bucket_id,name) VALUES ('vocab-audio','client-created.mp3');
      RAISE EXCEPTION '% inserted audio through a permissive policy', actor;
    EXCEPTION WHEN insufficient_privilege THEN NULL; END;

    INSERT INTO storage.objects(bucket_id,name) VALUES ('other','other.mp3');
    BEGIN
      UPDATE storage.objects SET bucket_id='vocab-audio' WHERE bucket_id='other';
      RAISE EXCEPTION '% moved another bucket object into vocab-audio', actor;
    EXCEPTION WHEN insufficient_privilege THEN NULL; END;

    UPDATE storage.objects SET name='renamed.mp3';
    GET DIAGNOSTICS changed = ROW_COUNT;
    IF changed <> 1 THEN RAISE EXCEPTION '% changed private audio or lost access to another bucket', actor; END IF;

    DELETE FROM storage.objects;
    GET DIAGNOSTICS changed = ROW_COUNT;
    IF changed <> 1 THEN RAISE EXCEPTION '% deleted private audio or lost access to another bucket', actor; END IF;
    EXECUTE 'RESET ROLE';
  END LOOP;
END $$;

DO $$ BEGIN
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id='vocab-audio' AND name IN (
    'seed/v1/fr/' || encode(sha256(convert_to('v1|fr|salut', 'UTF8')), 'hex') || '.mp3',
    'users/00000000-0000-0000-0000-000000000001/own.mp3')) <> 2 THEN
    RAISE EXCEPTION 'Client writes changed a published or owner-readable audio object';
  END IF;
END $$;
ROLLBACK;
