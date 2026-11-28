BEGIN;

-- When Storage has object versioning, previous uploads and delete markers
-- can share a path with the object served by an unversioned download.
-- Read optional Storage-managed fields without requiring that newer schema.
CREATE VIEW vocabulary_private.current_vocab_audio_objects AS
  SELECT o.id, o.name, o.version, o.user_metadata
  FROM storage.objects o
  WHERE o.bucket_id = 'vocab-audio' AND (to_jsonb(o) ->> 'archived_at') IS NULL
    AND (to_jsonb(o) ->> 'is_delete_marker') IS DISTINCT FROM 'true';
REVOKE ALL ON vocabulary_private.current_vocab_audio_objects FROM PUBLIC, anon, authenticated, service_role;

-- A service-role read bypasses the Storage and manifest RLS. Verify the same
-- physical object identity here before reusing a seed asset for a user.
CREATE FUNCTION public.seed_audio_is_published(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.published_audio_assets p
    JOIN vocabulary_private.current_vocab_audio_objects o
      ON o.name = p.path AND o.id = p.storage_id AND o.version = p.storage_version
    WHERE p.path = p_path
  );
$$;
REVOKE ALL ON FUNCTION public.seed_audio_is_published(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.seed_audio_is_published(text) TO service_role;

-- Reuse the same current-object lookup when the publisher verifies its
-- receipt. An archived version alone cannot satisfy a republication.
CREATE OR REPLACE FUNCTION public.publish_seed_audio_asset(p_path text)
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
    FROM vocabulary_private.current_vocab_audio_objects WHERE name = p_path;
  IF NOT FOUND OR NULLIF(object_version, '') IS NULL THEN
    RETURN false;
  END IF;
  IF EXISTS (SELECT 1 FROM public.published_audio_assets
      WHERE path = p_path AND storage_id = object_id AND storage_version = object_version) THEN
    RETURN true;
  END IF;
  -- A timed-out immutable upload can commit after the lease expires.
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

-- Repair an installed policy that the previous substring check could accept.
DROP POLICY IF EXISTS lists_friends ON public.vocabulary_lists;
CREATE POLICY lists_friends ON public.vocabulary_lists FOR SELECT TO PUBLIC
USING (visibility = 'friends' AND is_deleted IS NOT TRUE AND EXISTS (
  SELECT 1 FROM public.friendships f
  WHERE f.consent_verified
    AND ((f.user_a_id = auth.uid() AND f.user_b_id = vocabulary_lists.owner_id)
      OR (f.user_b_id = auth.uid() AND f.user_a_id = vocabulary_lists.owner_id))
));

CREATE FUNCTION e2e_private.content_read_policies_ready()
RETURNS boolean LANGUAGE sql STABLE SET search_path = '' AS $$
  WITH expected(table_name, policy, command, role_id, predicate, write_predicate) AS (
    VALUES
      ('public.vocabulary_lists', 'lists_friends', 'r', 0::oid,
       '((visibility = ''friends''::text) AND (is_deleted IS NOT TRUE) AND (EXISTS ( SELECT 1
   FROM public.friendships f
  WHERE (f.consent_verified AND (((f.user_a_id = auth.uid()) AND (f.user_b_id = vocabulary_lists.owner_id)) OR ((f.user_b_id = auth.uid()) AND (f.user_a_id = vocabulary_lists.owner_id)))))))',
       NULL),
      ('public.vocabulary_lists', 'lists_public', 'r', to_regrole('authenticated')::oid,
       '((visibility = ''public''::text) AND (is_deleted IS NOT TRUE))', NULL),
      ('public.vocabulary_lists', 'lists_owner', '*', 0::oid,
       '(owner_id = auth.uid())', NULL),
      ('public.concepts', 'concepts_via_list', '*', 0::oid,
       '(owner_id = auth.uid())', '((owner_id = auth.uid()) AND (list_id IS NOT NULL))'),
      ('public.concepts', 'concepts_shared_read', 'r', to_regrole('authenticated')::oid,
       '((is_deleted IS NOT TRUE) AND (EXISTS ( SELECT 1
   FROM public.vocabulary_lists l
  WHERE ((l.owner_id = concepts.owner_id) AND (l.id = concepts.list_id) AND (l.is_deleted IS NOT TRUE)))))',
       NULL),
      ('public.word_variants', 'variants_via_concept', '*', 0::oid,
       '(owner_id = auth.uid())', '((owner_id = auth.uid()) AND (concept_id IS NOT NULL))'),
      ('public.word_variants', 'variants_shared_read', 'r', to_regrole('authenticated')::oid,
       '((is_deleted IS NOT TRUE) AND (EXISTS ( SELECT 1
   FROM public.concepts c
  WHERE ((c.owner_id = word_variants.owner_id) AND (c.id = word_variants.concept_id) AND (c.is_deleted IS NOT TRUE)))))',
       NULL)
  ), permissive_reads AS (
    SELECT p.*, t.relrowsecurity
    FROM pg_catalog.pg_policy p JOIN pg_catalog.pg_class t ON t.oid = p.polrelid
    WHERE p.polrelid IN (to_regclass('public.vocabulary_lists'), to_regclass('public.concepts'),
                         to_regclass('public.word_variants'))
      AND p.polpermissive AND p.polcmd IN ('r', '*')
  )
  -- A separate permissive policy can bypass the guarded sharing predicate.
  SELECT (SELECT count(*) FROM permissive_reads) = 7
    AND (SELECT count(*) FROM expected e JOIN permissive_reads p
      ON p.polrelid = to_regclass(e.table_name) AND p.polname = e.policy
      WHERE p.relrowsecurity AND p.polcmd = e.command::"char"
        AND p.polroles = ARRAY[e.role_id]
        AND pg_catalog.pg_get_expr(p.polqual, p.polrelid) = e.predicate
        AND pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid) IS NOT DISTINCT FROM e.write_predicate) = 7;
$$;
REVOKE ALL ON FUNCTION e2e_private.content_read_policies_ready() FROM PUBLIC, anon, authenticated;

-- Earlier checks verify the required names, functions, events and enabled
-- state. A replacement trigger must not narrow those events with WHEN or
-- UPDATE OF, defer the check, or change the identity-tag arguments.
CREATE FUNCTION e2e_private.guard_trigger_scope_ready()
RETURNS boolean LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_trigger g
    JOIN pg_catalog.pg_class t ON t.oid = g.tgrelid
    WHERE t.relnamespace = to_regnamespace('public')
      AND g.tgfoid IN (
        to_regprocedure('e2e_private.guard_shared_write()'),
        to_regprocedure('public.keep_vocabulary_tombstone()'),
        to_regprocedure('public.guard_vocabulary_child_tombstone()'),
        to_regprocedure('vocabulary_private.keep_vocabulary_write_order()'),
        to_regprocedure('vocabulary_private.record_vocabulary_pull_change()'),
        to_regprocedure('vocabulary_private.fence_vocabulary_identity()'),
        to_regprocedure('vocabulary_private.capture_purged_catalog_identity()'),
        to_regprocedure('vocabulary_private.check_progress_variant_access()'),
        to_regprocedure('vocabulary_private.check_challenge_list_access()'),
        to_regprocedure('study_private.guard_profile_streak()')
      )
      AND (g.tgconstraint <> 0
        OR CASE WHEN g.tgname IN ('check_progress_variant_access', 'check_challenge_list_access', 'guard_profile_streak')
          THEN pg_catalog.pg_get_triggerdef(g.oid) IS DISTINCT FROM format(
            'CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON public.%I FOR EACH ROW '
            'WHEN ((CURRENT_USER = ANY (ARRAY[''anon''::name, ''authenticated''::name]))) EXECUTE FUNCTION %s',
            g.tgname, t.relname, g.tgfoid::regprocedure)
          ELSE g.tgqual IS NOT NULL END
        OR ARRAY(SELECT a.attname FROM pg_catalog.pg_attribute a
          WHERE a.attrelid = g.tgrelid AND a.attnum = ANY(g.tgattr)
          ORDER BY a.attname) IS DISTINCT FROM
          CASE WHEN g.tgname = 'vocabulary_identity_keep'
            THEN ARRAY['id', 'owner_id']::name[] ELSE ARRAY[]::name[] END
        OR g.tgargs IS DISTINCT FROM
          CASE WHEN g.tgfoid IN (to_regprocedure('vocabulary_private.fence_vocabulary_identity()'),
            to_regprocedure('vocabulary_private.capture_purged_catalog_identity()')) THEN
            convert_to(CASE t.relname WHEN 'vocabulary_lists' THEN 'list'
              WHEN 'concepts' THEN 'concept' WHEN 'word_variants' THEN 'variant' END, 'UTF8') || decode('00', 'hex')
            ELSE decode('', 'hex') END
      )
  );
$$;
REVOKE ALL ON FUNCTION e2e_private.guard_trigger_scope_ready() FROM PUBLIC, anon, authenticated;

ALTER FUNCTION public.e2e_patrol_contract() RENAME TO e2e_patrol_storage_contract;
ALTER FUNCTION public.e2e_patrol_storage_contract() SET SCHEMA e2e_private;
REVOKE ALL ON FUNCTION e2e_private.e2e_patrol_storage_contract() FROM PUBLIC, anon, authenticated;
CREATE FUNCTION public.e2e_patrol_contract()
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT CASE WHEN e2e_private.e2e_patrol_storage_contract() = 'study-catalog-v3'
    AND e2e_private.content_read_policies_ready()
    AND e2e_private.guard_trigger_scope_ready()
    THEN 'study-catalog-v4' END;
$$;
REVOKE ALL ON FUNCTION public.e2e_patrol_contract() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.e2e_patrol_contract() TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.reset_e2e_account(p_scenario_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF public.e2e_patrol_contract() IS DISTINCT FROM 'study-catalog-v4' THEN
    RAISE EXCEPTION 'Patrol schema is unavailable; reset refused' USING ERRCODE = '55000';
  END IF;
  RETURN e2e_private.reset_e2e_account(p_scenario_id);
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
