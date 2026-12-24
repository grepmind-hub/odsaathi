import importlib.util
import json
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest import mock

runner_path = Path(__file__).with_name('replay_migrations_091_qa.py')
spec = importlib.util.spec_from_file_location('replay_091', runner_path)
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

class ReplayTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = runner.load_inputs()

    def test_pinned_inventory_and_atomic_receipt(self):
        self.assertEqual(len(self.files), 117)
        sql = runner.build_script(self.files)
        self.assertIn('pg_advisory_lock(910091,110)', sql)
        start = sql.index('Applying 091_')
        end = sql.index('Applying 092_', start)
        segment = sql[start:end]
        self.assertIn("VALUES ('091'", segment)
        self.assertIn('commercial_policies', segment)
        self.assertIn('approval_reference', segment)
        self.assertNotIn('FROM public.commercial_commission_policies', segment)
        self.assertIn("VALUES ('complete'", sql[end:])

    def test_refuses_changed_migrations(self):
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            migrations, support = base / 'migrations', base / 'support'
            migrations.mkdir(); support.mkdir()
            for path in runner.MIGRATIONS.glob('[0-9][0-9][0-9]_*.sql'):
                shutil.copyfile(path, migrations / path.name)
            for path in runner.SUPPORT.iterdir():
                if path.is_file(): shutil.copyfile(path, support / path.name)
            with mock.patch.object(runner, 'MIGRATIONS', migrations), mock.patch.object(runner, 'SUPPORT', support):
                target = next(migrations.glob('091_*.sql'))
                original = target.read_bytes()
                target.write_bytes(original + b'\n-- changed\n')
                with self.assertRaises(runner.Refusal): runner.load_inputs()
                target.write_bytes(original)

    def test_refuses_extra_migration(self):
        with tempfile.TemporaryDirectory() as td:
            migrations = Path(td)
            for path in runner.MIGRATIONS.glob('[0-9][0-9][0-9]_*.sql'):
                shutil.copyfile(path, migrations / path.name)
            (migrations / '118_unreviewed.sql').write_text('SELECT 1;')
            with mock.patch.object(runner, 'MIGRATIONS', migrations):
                with self.assertRaises(runner.Refusal): runner.load_inputs()

    def test_refuses_nonisolated_container_before_network_inspection(self):
        container = {'Config': {'Labels': {'abashyaka.qa.purpose': runner.LABEL}, 'Env': ['POSTGRES_DB=m091_replay_qa','POSTGRES_USER=postgres','POSTGRES_PASSWORD=' + 'q' * 40]},
                     'Image': runner.IMAGE_ID, 'HostConfig': {'Tmpfs': {'/var/lib/postgresql/data':'rw'}, 'PortBindings': {'5432/tcp':[{}]}, 'Privileged':False},
                     'Id':'b'*64, 'Mounts': [], 'State': {'Status':'running'}, 'NetworkSettings': {'Networks': {'qa':{'NetworkID':'a'*64}}}}
        with mock.patch.object(runner.subprocess, 'check_output', return_value=json.dumps([container]).encode()):
            with self.assertRaises(runner.Refusal): runner.inspect_qa('abashyaka-m091-replay-test')
        with self.assertRaises(runner.Refusal): runner.inspect_qa('abashyaka-postgres')

    def test_refuses_external_network_and_extra_privileges(self):
        container = {'Config': {'Labels': {'abashyaka.qa.purpose': runner.LABEL}, 'Env': ['POSTGRES_DB=m091_replay_qa','POSTGRES_USER=postgres','POSTGRES_PASSWORD=' + 'q' * 40]},
                     'Image': runner.IMAGE_ID, 'HostConfig': {'Tmpfs': {'/var/lib/postgresql/data':'rw'}, 'PortBindings': {}, 'Privileged':False},
                     'Id':'b'*64, 'Mounts': [], 'State': {'Status':'running'}, 'NetworkSettings': {'Networks': {'qa':{'NetworkID':'a'*64}}}}
        outputs = [json.dumps([container]).encode(), json.dumps([{'Internal':False}]).encode()]
        with mock.patch.object(runner.subprocess, 'check_output', side_effect=outputs):
            with self.assertRaises(runner.Refusal): runner.inspect_qa('abashyaka-m091-replay-test')
        container['HostConfig']['CapAdd'] = ['SYS_ADMIN']
        with mock.patch.object(runner.subprocess, 'check_output', return_value=json.dumps([container]).encode()):
            with self.assertRaises(runner.Refusal): runner.inspect_qa('abashyaka-m091-replay-test')

if __name__ == '__main__':
    unittest.main()
