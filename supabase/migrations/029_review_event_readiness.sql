BEGIN;

-- Restore the original owner boundary on existing installations. Extra
-- permissive policies or unexpected effective grants still fail preflight.
ALTER TABLE public.review_events ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS review_events_own ON public.review_events;
CREATE POLICY review_events_own ON public.review_events FOR ALL TO authenticated
USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE FUNCTION e2e_private.review_event_boundary_ready()
RETURNS boolean LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM pg_catalog.pg_class t
    WHERE t.oid = to_regclass('public.review_events')
      AND t.relrowsecurity
      AND NOT EXISTS (
        SELECT 1 FROM pg_catalog.pg_roles r
        WHERE r.rolname IN ('anon', 'authenticated')
          AND (r.rolsuper OR r.rolbypassrls OR pg_has_role(r.oid, t.relowner, 'USAGE'))
      )
      AND has_table_privilege('authenticated', t.oid, 'SELECT')
      AND has_table_privilege('authenticated', t.oid, 'INSERT')
      AND has_table_privilege('authenticated', t.oid, 'UPDATE')
      AND has_table_privilege('authenticated', t.oid, 'DELETE')
      AND NOT has_table_privilege('authenticated', t.oid, 'TRUNCATE,REFERENCES,TRIGGER')
      AND NOT has_any_column_privilege('authenticated', t.oid, 'REFERENCES')
      AND NOT has_table_privilege('anon', t.oid, 'DELETE,TRUNCATE,TRIGGER')
      AND NOT has_any_column_privilege('anon', t.oid, 'SELECT,INSERT,UPDATE,REFERENCES')
      AND (SELECT count(*) FROM pg_catalog.pg_policy p
        WHERE p.polrelid = t.oid AND p.polpermissive) = 1
      AND EXISTS (
        SELECT 1 FROM pg_catalog.pg_policy p
        WHERE p.polrelid = t.oid AND p.polpermissive
          AND p.polname = 'review_events_own' AND p.polcmd = '*'
          AND p.polroles = ARRAY[to_regrole('authenticated')::oid]
          AND pg_catalog.pg_get_expr(p.polqual, p.polrelid) = '(user_id = auth.uid())'
          AND pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid) = '(user_id = auth.uid())'
      )
  );
$$;
REVOKE ALL ON FUNCTION e2e_private.review_event_boundary_ready() FROM PUBLIC, anon, authenticated;

ALTER FUNCTION public.e2e_patrol_contract() RENAME TO e2e_patrol_content_contract;
ALTER FUNCTION public.e2e_patrol_content_contract() SET SCHEMA e2e_private;
REVOKE ALL ON FUNCTION e2e_private.e2e_patrol_content_contract() FROM PUBLIC, anon, authenticated;
CREATE FUNCTION public.e2e_patrol_contract()
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT CASE WHEN e2e_private.e2e_patrol_content_contract() = 'study-catalog-v4'
    AND e2e_private.review_event_boundary_ready()
    THEN 'study-catalog-v5' END;
$$;
REVOKE ALL ON FUNCTION public.e2e_patrol_contract() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.e2e_patrol_contract() TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.reset_e2e_account(p_scenario_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF public.e2e_patrol_contract() IS DISTINCT FROM 'study-catalog-v5' THEN
    RAISE EXCEPTION 'Patrol schema is unavailable; reset refused' USING ERRCODE = '55000';
  END IF;
  RETURN e2e_private.reset_e2e_account(p_scenario_id);
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
