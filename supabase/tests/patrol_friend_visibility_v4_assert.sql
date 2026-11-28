-- Migration 028 must restore the policy and keep the old rows intact.
BEGIN;
SELECT set_config('request.jwt.claim.sub','28000000-0000-4000-8000-000000000001',true);
SET LOCAL ROLE authenticated;
DO $$ BEGIN
  IF public.e2e_patrol_contract() IS DISTINCT FROM 'study-catalog-v4'
    OR EXISTS (SELECT 1 FROM public.vocabulary_lists WHERE id='28000000-0000-4000-8000-000000000003')
    OR EXISTS (SELECT 1 FROM public.concepts WHERE id='28000000-0000-4000-8000-000000000004')
    OR EXISTS (SELECT 1 FROM public.word_variants WHERE id='28000000-0000-4000-8000-000000000005') THEN
    RAISE EXCEPTION 'Migration 028 left the legacy friend content readable';
  END IF;
END $$;
SET LOCAL ROLE service_role;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.friendships WHERE user_a_id='28000000-0000-4000-8000-000000000001'
      AND user_b_id='28000000-0000-4000-8000-000000000002' AND consent_verified IS FALSE)
    OR NOT EXISTS (SELECT 1 FROM public.vocabulary_lists WHERE id='28000000-0000-4000-8000-000000000003'
      AND visibility='friends' AND is_deleted IS FALSE)
    OR NOT EXISTS (SELECT 1 FROM public.word_variants WHERE id='28000000-0000-4000-8000-000000000005'
      AND word='private' AND is_deleted IS FALSE) THEN
    RAISE EXCEPTION 'The upgrade modified the old friendship or its content';
  END IF;
END $$;
ROLLBACK;
