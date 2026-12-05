import importlib.util
from pathlib import Path
import unittest

_SPEC = importlib.util.spec_from_file_location('recette_env', Path(__file__).parent / 'recette_env.py')
recette_env = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(recette_env)


class RecetteEnvTest(unittest.TestCase):
    def test_keeps_the_loopback_api_and_its_anon_key(self):
        env = recette_env.recette_env({'API_URL': 'http://127.0.0.1:54321/', 'ANON_KEY': 'k', 'SERVICE_ROLE_KEY': 's'})
        self.assertEqual(env, {'SUPABASE_URL': 'http://127.0.0.1:54321', 'SUPABASE_ANON_KEY': 'k'})

    def test_refuses_a_stack_outside_the_loopback_interface(self):
        for url in ['http://192.168.1.10:54321', 'https://abc.supabase.co']:
            with self.assertRaises(ValueError):
                recette_env.recette_env({'API_URL': url, 'ANON_KEY': 'k'})


if __name__ == '__main__':
    unittest.main()
