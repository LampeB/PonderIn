-- Disposable database only, after 027. The minimal Storage fixture reflects
-- the object identity, version and user_metadata committed by the Storage API.
BEGIN;
DO $$
DECLARE
  asset_path text := 'seed/v1/fr/' || encode(sha256(convert_to('v1|fr|bonjour', 'UTF8')), 'hex') || '.mp3';
  different_path text := 'seed/v1/fr/' || encode(sha256(convert_to('v1|fr|merci', 'UTF8')), 'hex') || '.mp3';
  first_token uuid;
  second_token uuid;
BEGIN
  IF has_table_privilege('service_role', 'public.published_audio_assets', 'INSERT')
    OR has_table_privilege('service_role', 'vocabulary_private.seed_audio_upload_receipts', 'INSERT')
    OR has_function_privilege('authenticated', 'public.prepare_seed_audio_upload(text,uuid)', 'EXECUTE')
    OR has_function_privilege('authenticated', 'public.publish_seed_audio_asset(text)', 'EXECUTE')
    OR has_function_privilege('anon', 'public.prepare_seed_audio_upload(text,uuid)', 'EXECUTE')
    OR has_function_privilege('anon', 'public.publish_seed_audio_asset(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'A role can bypass the seed publication boundary';
  END IF;
  SET LOCAL ROLE service_role;
  first_token := public.acquire_seed_audio_generation(asset_path);
  IF first_token IS NULL
    OR public.prepare_seed_audio_upload(asset_path, gen_random_uuid()) IS DISTINCT FROM false
    OR public.prepare_seed_audio_upload(different_path, first_token) IS DISTINCT FROM false
    OR public.prepare_seed_audio_upload(asset_path, first_token) IS DISTINCT FROM true
    OR public.publish_seed_audio_asset(asset_path) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Prepare/publish did not require the exact lease and actual upload';
  END IF;
  PERFORM public.release_audio_generation(asset_path, first_token);
  second_token := public.acquire_seed_audio_generation(asset_path);
  IF second_token IS NULL
    OR public.prepare_seed_audio_upload(asset_path, second_token) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Could not prepare a subsequent retry lease';
  END IF;
  -- Model actual Storage metadata after a prior upload committed late with
  -- its ACK lost. Reusing its token on a different path cannot attest it.
  INSERT INTO storage.objects(bucket_id, name, version, user_metadata) VALUES
    ('vocab-audio', asset_path, gen_random_uuid()::text, jsonb_build_object('seed_upload_token', first_token)),
    ('vocab-audio', different_path, gen_random_uuid()::text, jsonb_build_object('seed_upload_token', first_token));
  IF public.prepare_seed_audio_upload(asset_path, second_token) IS DISTINCT FROM false
    OR public.publish_seed_audio_asset(different_path) IS DISTINCT FROM false
    OR public.publish_seed_audio_asset(asset_path) IS DISTINCT FROM true
    OR public.publish_seed_audio_asset(asset_path) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Publication did not recover just the recorded upload';
  END IF;
  SET LOCAL ROLE authenticated;
  IF (SELECT count(*) FROM storage.objects
      WHERE bucket_id = 'vocab-audio' AND name IN (asset_path, different_path)) <> 1
    OR NOT EXISTS (SELECT 1 FROM public.published_audio_assets
      WHERE path = asset_path AND storage_version IS NOT NULL) THEN
    RAISE EXCEPTION 'An authenticated client did not see exactly the attested version';
  END IF;
  SET LOCAL ROLE anon;
  IF EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'vocab-audio' AND name = asset_path) THEN
    RAISE EXCEPTION 'An anonymous client can access attested seed audio';
  END IF;
  SET LOCAL ROLE service_role;
  UPDATE storage.objects SET version = gen_random_uuid()::text
    WHERE bucket_id = 'vocab-audio' AND name = asset_path;
  IF public.publish_seed_audio_asset(asset_path) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'A replacement version could reuse consumed provenance';
  END IF;
  SET LOCAL ROLE authenticated;
  IF EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'vocab-audio' AND name = asset_path) THEN
    RAISE EXCEPTION 'A replacement version could reuse the previous attestation';
  END IF;
END $$;
ROLLBACK;
