-- Disposable historical upgrade database only, immediately before 028.
BEGIN;
INSERT INTO auth.users(id,email) VALUES
  ('28000000-0000-4000-8000-000000000001','p9-reader@example.invalid'),
  ('28000000-0000-4000-8000-000000000002','p9-owner@example.invalid');
INSERT INTO public.vocabulary_lists(owner_id,id,name,visibility) VALUES
  ('28000000-0000-4000-8000-000000000002','28000000-0000-4000-8000-000000000003','Friends only','friends');
INSERT INTO public.concepts(owner_id,id,list_id) VALUES
  ('28000000-0000-4000-8000-000000000002','28000000-0000-4000-8000-000000000004','28000000-0000-4000-8000-000000000003');
INSERT INTO public.word_variants(owner_id,id,concept_id,word,lang_code) VALUES
  ('28000000-0000-4000-8000-000000000002','28000000-0000-4000-8000-000000000005','28000000-0000-4000-8000-000000000004','private','en');
INSERT INTO public.friendships(user_a_id,user_b_id) VALUES
  ('28000000-0000-4000-8000-000000000001','28000000-0000-4000-8000-000000000002');

SELECT set_config('request.jwt.claim.sub','28000000-0000-4000-8000-000000000001',true);
SET LOCAL ROLE authenticated;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM public.vocabulary_lists WHERE id='28000000-0000-4000-8000-000000000003')
    OR EXISTS (SELECT 1 FROM public.word_variants WHERE id='28000000-0000-4000-8000-000000000005') THEN
    RAISE EXCEPTION 'Unconfirmed friendship was readable before weakening the policy';
  END IF;
END $$;
RESET ROLE;
DO $$
DECLARE weaken text;
BEGIN
  SELECT format('ALTER POLICY lists_friends ON public.vocabulary_lists USING (%s)',
    replace(pg_get_expr(polqual, polrelid), 'f.consent_verified', '(f.consent_verified IS NOT NULL)'))
    INTO STRICT weaken FROM pg_policy
    WHERE polrelid = 'public.vocabulary_lists'::regclass AND polname = 'lists_friends';
  EXECUTE weaken;
END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN
  IF public.e2e_patrol_contract() IS DISTINCT FROM 'study-catalog-v3'
    OR (SELECT count(*) FROM public.vocabulary_lists WHERE id='28000000-0000-4000-8000-000000000003') <> 1
    OR (SELECT count(*) FROM public.word_variants WHERE id='28000000-0000-4000-8000-000000000005') <> 1 THEN
    RAISE EXCEPTION 'The historical v3 false positive and real content exposure were not reproduced';
  END IF;
END $$;
COMMIT;
