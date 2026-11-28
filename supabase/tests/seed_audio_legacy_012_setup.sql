-- Disposable upgrade database only, before 025 and 027. The names are the
-- same canonical paths that the current publisher would compute for the words.
BEGIN;
SET LOCAL ROLE authenticated;
INSERT INTO storage.objects(bucket_id, name, version, user_metadata)
SELECT 'vocab-audio',
  'seed/v1/fr/' || encode(sha256(convert_to('v1|fr|' || word, 'UTF8')), 'hex') || '.mp3',
  gen_random_uuid()::text, jsonb_build_object('seed_upload_token', gen_random_uuid())
FROM (VALUES ('bonjour'), ('merci')) AS words(word);
SET LOCAL ROLE service_role;
INSERT INTO public.published_audio_assets(path)
  VALUES ('seed/v1/fr/' || encode(sha256(convert_to('v1|fr|bonjour', 'UTF8')), 'hex') || '.mp3');
COMMIT;
