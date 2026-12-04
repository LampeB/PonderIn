"""Guards of tool/local-supabase.py, without network, Docker or Deno."""
import hashlib
import importlib.util
import io
import tarfile
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location('local_supabase', ROOT / 'tool' / 'local-supabase.py')
local = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(local)


def archive(content: bytes) -> bytes:
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode='w:gz') as bundle:
        member = tarfile.TarInfo('supabase')
        member.size = len(content)
        bundle.addfile(member, io.BytesIO(content))
    return buffer.getvalue()


class Response(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()


class LocalSupabaseTest(unittest.TestCase):
    def run_main(self, *argv):
        with redirect_stdout(io.StringIO()), mock.patch.object(local, 'cli') as cli:
            return local.main(['local-supabase.py', *argv]), cli

    def test_refuses_the_repository_a_folder_inside_it_and_its_parents(self):
        for folder in (ROOT, ROOT / 'supabase', ROOT.parent):
            for command in ('start', 'stop'):
                with self.subTest(folder=folder, command=command):
                    code, cli = self.run_main(command, str(folder))
                    self.assertEqual(code, 2)
                    cli.assert_not_called()
        self.assertTrue((ROOT / 'supabase' / 'migrations').is_dir())

    def test_keeps_a_supabase_folder_that_it_did_not_stage(self):
        with tempfile.TemporaryDirectory() as directory:
            foreign = Path(directory) / 'supabase' / 'config.toml'
            foreign.parent.mkdir()
            foreign.write_text('project_id = "someone-else"\n', encoding='utf-8')
            with mock.patch.object(local.deploy, 'deno_version_error', return_value=None):
                code, cli = self.run_main('start', directory)
            self.assertEqual(code, 2)
            cli.assert_not_called()
            self.assertEqual(foreign.read_text(encoding='utf-8'), 'project_id = "someone-else"\n')

    def test_stages_numbered_migrations_then_the_unnumbered_ones_last(self):
        with tempfile.TemporaryDirectory() as directory, \
                mock.patch.object(local.deploy, 'bundle_functions') as bundle:
            bundle.side_effect = lambda functions, entries, stage: (stage / 'functions').mkdir()
            local.stage(Path(directory))
            staged = sorted(p.name for p in (Path(directory) / 'supabase' / 'migrations').glob('*.sql'))
            sources = sorted(p.name for p in (ROOT / 'supabase' / 'migrations').glob('*.sql'))
            self.assertEqual(len(staged), len(sources))
            self.assertTrue(staged[-1].endswith('_add_subscription_type.sql'), staged[-1])
            self.assertTrue(all(name[:3].isdigit() for name in staged))
            config = (Path(directory) / 'supabase' / 'config.toml').read_text(encoding='utf-8')
            self.assertTrue(config.startswith(local.CONFIG))
            self.assertIn('[functions.seed-audio-publish]\nverify_jwt = false', config)
            # A second start replaces the folder that the first one staged.
            local.stage(Path(directory))

    def test_install_rejects_an_archive_that_does_not_match_the_pin(self):
        with tempfile.TemporaryDirectory() as directory, \
                mock.patch.object(local.urllib.request, 'urlopen', return_value=Response(archive(b'tampered'))):
            with self.assertRaises(ValueError):
                local.install(Path(directory))
            self.assertFalse((Path(directory) / 'supabase').exists())

    def test_install_writes_the_binary_of_a_matching_archive(self):
        data = archive(b'#!/bin/sh\n')
        with tempfile.TemporaryDirectory() as directory, \
                mock.patch.object(local, 'CLI_SHA256', hashlib.sha256(data).hexdigest()), \
                mock.patch.object(local.urllib.request, 'urlopen', return_value=Response(data)):
            binary = local.install(Path(directory))
            self.assertEqual(binary.read_bytes(), b'#!/bin/sh\n')
            self.assertTrue(binary.stat().st_mode & 0o100)


if __name__ == '__main__':
    unittest.main()
