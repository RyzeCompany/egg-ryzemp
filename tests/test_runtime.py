import json
import pathlib
import subprocess
import unittest
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]


class RuntimeTests(unittest.TestCase):
    def options(self, **env):
        return subprocess.run(['bash', '-euc', 'source installer/options.sh; echo "$jit" "${args[@]}"'],
                              cwd=ROOT, env=env, text=True, capture_output=True)

    def test_config_preserves_server_settings(self):
        result = self.options()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines()[-1].strip(), '64')

    def test_low_memory_and_overrides(self):
        result = self.options(SERVER_MEMORY='2048', RYZEMP_PROFILE='auto', RYZEMP_JIT_BUFFER='auto',
                              RYZEMP_TRANSPORT='nethernet', RYZEMP_SEED='-45', RYZEMP_DIMENSIONS='true',
                              RYZEMP_ENGINE='php', RYZEMP_WORKERS='2', RYZEMP_COMPRESSION='3')
        self.assertEqual(result.returncode, 0, result.stderr)
        for expected in ('32 --performance-profile=economy', '--settings.async-workers=2', '--enable-raknet=on', '--enable-nethernet=on', 'Solo ingresos NetherNet',
                         '--level-seed=-45', '--dimensions.enabled=true', '--network.compression-level=3',
                         '--chunk-generation.vanilla-native.enabled=false'):
            self.assertIn(expected, result.stdout)

    def test_invalid_values(self):
        for key, value in [('ENGINE', 'invalid'), ('WORKERS', '0'), ('MEMORY', '10'), ('COMPRESSION', '10'),
                           ('PREGEN_RADIUS', '65'), ('SEED', 'x --test'), ('JIT_BUFFER', '999')]:
            with self.subTest(key=key):
                self.assertNotEqual(self.options(**{'RYZEMP_' + key: value}).returncode, 0)

    def test_embedded_updater_matches_source(self):
        egg = json.loads((ROOT / 'egg-ryze-m-p.json').read_text())
        script = egg['scripts']['installation']['script']
        self.assertLess(len(script.encode()), 65536)
        self.assertEqual(json.loads(egg['config']['startup'])['done'], 'RYZEMP_SERVER_READY')
        self.assertNotIn('MULTIVERSION', str(egg['variables']))
        subprocess.run(['bash', '-n'], input=script, text=True, check=True)
        with tempfile.TemporaryDirectory() as path:
            snippet = script[script.index('cat > "$stage/start-ryzemp.sh"'):script.index('python3 "$stage/update.py"')]
            subprocess.run(['bash', '-eu'], input=snippet, env={'stage': path}, text=True, check=True)
            self.assertEqual((pathlib.Path(path) / 'update.py').read_bytes(), (ROOT / 'installer/update.py').read_bytes())
            subprocess.run(['bash', '-n', path + '/start-ryzemp.sh'], check=True)
