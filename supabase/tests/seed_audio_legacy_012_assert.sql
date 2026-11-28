-- The additive upgrade preserves old objects and manifest records for
-- inspection, but both legacy paths must stay private even after republication.
BEGIN;
DO $$
DECLARE
  manifested text := 'seed/v1/fr/' || encode(sha256(convert_to('v1|fr|bonjour', 'UTF8')), 'hex') || '.mp3';
  unmanifested text := 'seed/v1/fr/' || encode(sha256(convert_to('v1|fr|merci', 'UTF8')), 'hex') || '.mp3';
BEGIN
  SET LOCAL ROLE service_role;
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'vocab-audio'
      AND name IN (manifested, unmanifested)) <> 2
    OR NOT EXISTS (SELECT 1 FROM public.published_audio_assets
      WHERE path = manifested AND storage_id IS NULL AND storage_version IS NULL) THEN
    RAISE EXCEPTION 'The upgrade removed or promoted a historical object or manifest';
  END IF;
  IF public.publish_seed_audio_asset(manifested) IS DISTINCT FROM false
    OR public.publish_seed_audio_asset(unmanifested) IS DISTINCT FROM false
    OR public.seed_audio_is_published(manifested) IS DISTINCT FROM false
    OR public.seed_audio_is_published(unmanifested) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'A client upload from historical 012 was attested';
  END IF;
  SET LOCAL ROLE authenticated;
  IF EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'vocab-audio'
      AND name IN (manifested, unmanifested))
    OR EXISTS (SELECT 1 FROM public.published_audio_assets
      WHERE path IN (manifested, unmanifested)) THEN
    RAISE EXCEPTION 'A historical upload or its path-only manifest is visible to a client';
  END IF;
END $$;
ROLLBACK;
