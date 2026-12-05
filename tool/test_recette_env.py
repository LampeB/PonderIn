import unittest

from recette_env import recette_env

DEV = {'SUPABASE_URL': 'https://example-ref.supabase.co', 'SUPABASE_ANON_KEY': 'anon', 'REVENUECAT_API_KEY': 'rc'}


class RecetteEnvTest(unittest.TestCase):
    def test_points_the_build_at_the_relay_and_keeps_other_keys(self):
        env = recette_env(DEV, ' https://staging.acme.workers.dev/ ', 'abc1234')
        self.assertEqual(env, dict(DEV, SUPABASE_URL='https://staging.acme.workers.dev',
                                   TEST_TOOLS='true', GIT_SHA='abc1234'))
        self.assertEqual(DEV['SUPABASE_URL'], 'https://example-ref.supabase.co')
        self.assertEqual(recette_env(DEV, 'https://ponderin-staging.acme.workers.dev')['SUPABASE_URL'],
                         'https://ponderin-staging.acme.workers.dev')

    def test_rejects_addresses_that_do_not_name_a_test_environment(self):
        for url in ['https://example-ref.supabase.co', 'http://staging.acme.workers.dev',
                    'https://prod.acme.workers.dev', 'https://staging-prod.acme.workers.dev', 'https://mystaging.acme.workers.dev',
                    'https://staging.acme.workers.dev/rest/v1', 'staging.acme.workers.dev']:
            with self.assertRaises(ValueError, msg=url):
                recette_env(DEV, url)

    def test_requires_the_anon_key(self):
        with self.assertRaises(ValueError):
            recette_env({'SUPABASE_URL': 'https://example-ref.supabase.co'}, 'https://staging.acme.workers.dev')


if __name__ == '__main__':
    unittest.main()
