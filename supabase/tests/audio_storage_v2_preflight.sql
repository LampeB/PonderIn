-- Disposable historical 012 upgrade database only, immediately before 027.
-- Expose the old preflight's blind spot and leave the mutation in place to
-- prove 027 reinstalls the healthy policy on an existing installation.
BEGIN;
ALTER POLICY "vocab audio authenticated boundary" ON storage.objects USING (true);
SET LOCAL ROLE anon;
DO $$ BEGIN
  IF public.e2e_patrol_contract() IS DISTINCT FROM 'study-catalog-v2' THEN
    RAISE EXCEPTION 'The historical v2 false-positive fixture was not reproduced';
  END IF;
END $$;
COMMIT;
