BEGIN;

-- Keep the historical paths for inspection. None of those rows had evidence
-- tying the manifest entry to a publisher upload or to the object's bytes.
ALTER TABLE public.published_audio_assets
  ADD COLUMN storage_id uuid,
  ADD COLUMN storage_version text,
  ADD CHECK ((storage_id IS NULL) = (storage_version IS NULL));
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.published_audio_assets FROM service_role;
ALTER POLICY published_audio_read ON public.published_audio_assets
  USING (storage_id IS NOT NULL AND storage_version IS NOT NULL);

CREATE TABLE vocabulary_private.seed_audio_upload_receipts (
  path text NOT NULL,
  token uuid NOT NULL,
  PRIMARY KEY (path, token)
);
REVOKE ALL ON vocabulary_private.seed_audio_upload_receipts FROM PUBLIC, anon, authenticated, service_role;

-- Reinstall both read boundaries for existing projects. The identity and
-- version come from Storage, which commits them together with user_metadata.
DROP POLICY IF EXISTS "vocab audio anonymous boundary" ON storage.objects;
DROP POLICY IF EXISTS "vocab audio authenticated boundary" ON storage.objects;
CREATE POLICY "vocab audio anonymous boundary" ON storage.objects
  AS RESTRICTIVE FOR SELECT TO anon
  USING (bucket_id IS DISTINCT FROM 'vocab-audio');
CREATE POLICY "vocab audio authenticated boundary" ON storage.objects
  AS RESTRICTIVE FOR SELECT TO authenticated
  USING (bucket_id IS DISTINCT FROM 'vocab-audio'
    OR EXISTS (SELECT 1 FROM public.published_audio_assets p
      WHERE p.path = storage.objects.name AND p.storage_id = storage.objects.id
        AND p.storage_version = storage.objects.version)
    OR (split_part(name, '/', 1) = 'users' AND split_part(name, '/', 2) = auth.uid()::text));

CREATE FUNCTION e2e_private.audio_storage_reads_ready()
RETURNS boolean LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT (SELECT count(*) = 2
    FROM pg_catalog.pg_policy p
    JOIN (VALUES
      ('vocab audio anonymous boundary', 'anon',
       '(bucket_id IS DISTINCT FROM ''vocab-audio''::text)'),
      ('vocab audio authenticated boundary', 'authenticated',
       '((bucket_id IS DISTINCT FROM ''vocab-audio''::text) OR (EXISTS ( SELECT 1
   FROM public.published_audio_assets p
  WHERE ((p.path = objects.name) AND (p.storage_id = objects.id) AND (p.storage_version = objects.version)))) OR ((split_part(name, ''/''::text, 1) = ''users''::text) AND (split_part(name, ''/''::text, 2) = (auth.uid())::text)))'))
      AS expected(name, role, predicate) ON p.polname = expected.name
    WHERE p.polrelid = to_regclass('storage.objects')
      AND NOT p.polpermissive AND p.polcmd = 'r'
      AND p.polroles = ARRAY[to_regrole(expected.role)::oid]
      AND p.polwithcheck IS NULL
      AND pg_catalog.pg_get_expr(p.polqual, p.polrelid) = expected.predicate);
$$;
REVOKE ALL ON FUNCTION e2e_private.audio_storage_reads_ready() FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.prepare_seed_audio_upload(p_path text, p_token uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT e2e_private.audio_storage_writes_ready()
    OR NOT e2e_private.audio_storage_reads_ready()
    OR p_path IS NULL OR p_path COLLATE "C" !~ '^seed/v1/(fr|en|ko)/[0-9a-f]{64}\.mp3$'
    OR NOT EXISTS (SELECT 1 FROM public.audio_generation_leases
      WHERE path = p_path AND token = p_token AND expires_at > now())
    OR EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'vocab-audio' AND name = p_path)
  THEN
    RETURN false;
  END IF;
  INSERT INTO vocabulary_private.seed_audio_upload_receipts(path, token)
    VALUES (p_path, p_token) ON CONFLICT DO NOTHING;
  RETURN true;
END $$;
REVOKE ALL ON FUNCTION public.prepare_seed_audio_upload(text,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.prepare_seed_audio_upload(text,uuid) TO service_role;

CREATE FUNCTION public.publish_seed_audio_asset(p_path text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  object_id uuid;
  object_version text;
  upload_token text;
BEGIN
  IF NOT e2e_private.audio_storage_writes_ready()
    OR NOT e2e_private.audio_storage_reads_ready()
    OR p_path IS NULL OR p_path COLLATE "C" !~ '^seed/v1/(fr|en|ko)/[0-9a-f]{64}\.mp3$'
  THEN
    RETURN false;
  END IF;
  SELECT id, version, user_metadata ->> 'seed_upload_token'
    INTO object_id, object_version, upload_token
    FROM storage.objects WHERE bucket_id = 'vocab-audio' AND name = p_path;
  IF NOT FOUND OR NULLIF(object_version, '') IS NULL THEN
    RETURN false;
  END IF;
  IF EXISTS (SELECT 1 FROM public.published_audio_assets
      WHERE path = p_path AND storage_id = object_id AND storage_version = object_version) THEN
    RETURN true;
  END IF;
  -- Missing ACKs can outlive the lease. The private receipt is kept until its
  -- immutable upload can be observed, including across a subsequent lease.
  IF NOT EXISTS (SELECT 1 FROM vocabulary_private.seed_audio_upload_receipts
      WHERE path = p_path AND token::text = upload_token) THEN
    RETURN false;
  END IF;
  INSERT INTO public.published_audio_assets(path, storage_id, storage_version)
    VALUES (p_path, object_id, object_version)
    ON CONFLICT (path) DO UPDATE
      SET storage_id = EXCLUDED.storage_id, storage_version = EXCLUDED.storage_version;
  DELETE FROM vocabulary_private.seed_audio_upload_receipts WHERE path = p_path;
  RETURN true;
END $$;
REVOKE ALL ON FUNCTION public.publish_seed_audio_asset(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.publish_seed_audio_asset(text) TO service_role;

CREATE OR REPLACE FUNCTION public.e2e_isolation_ready()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT to_regclass('public.review_events') IS NOT NULL
    AND to_regclass('public.published_audio_assets') IS NOT NULL
    AND e2e_private.audio_storage_reads_ready()
    AND (SELECT count(*) = 4 FROM pg_catalog.pg_trigger
      WHERE tgrelid IN (to_regclass('public.friend_requests'), to_regclass('public.friendships'),
                       to_regclass('public.challenges'), to_regclass('public.variant_progress'))
        AND tgname = 'e2e_guard_shared_write'
        AND tgfoid = to_regprocedure('e2e_private.guard_shared_write()')
        AND tgenabled IN ('O', 'A')
        AND tgtype = 23); -- BEFORE INSERT OR UPDATE, FOR EACH ROW
$$;

CREATE OR REPLACE FUNCTION public.e2e_patrol_contract()
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT CASE WHEN e2e_private.e2e_patrol_study_contract() = 'study-catalog-v1'
    AND e2e_private.audio_storage_writes_ready()
    THEN 'study-catalog-v3' END;
$$;

CREATE OR REPLACE FUNCTION public.reset_e2e_account(p_scenario_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF public.e2e_patrol_contract() IS DISTINCT FROM 'study-catalog-v3' THEN
    RAISE EXCEPTION 'Patrol schema is unavailable; reset refused' USING ERRCODE = '55000';
  END IF;
  RETURN e2e_private.reset_e2e_account(p_scenario_id);
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
