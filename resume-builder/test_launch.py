import unittest
import subprocess
from unittest.mock import patch
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory

import launch


class WorkspacePortTests(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        state = patch.object(launch, 'PORT_FILE', Path(directory.name) / 'workspace-port', create=True)
        state.start()
        self.addCleanup(state.stop)

    def test_skips_an_unhealthy_service_and_uses_the_next_free_port(self):
        with patch.object(launch, 'healthy', return_value=False), patch.object(
            launch, 'port_in_use', side_effect=lambda port: port == 18897
        ):
            self.assertEqual(launch.choose_workspace_port(first=18897, end=18900), 18898)

    def test_remembers_its_origin_across_restarts(self):
        launch.PORT_FILE.write_text('18898')
        with patch.object(launch, 'healthy', return_value=False), patch.object(
            launch, 'port_in_use', return_value=False
        ):
            self.assertEqual(launch.choose_workspace_port(first=18897, end=18900), 18898)

    def test_does_not_silently_move_saved_data_when_preferred_port_is_busy(self):
        launch.PORT_FILE.write_text('18898')
        with patch.object(launch, 'healthy', return_value=False), patch.object(
            launch, 'port_in_use', return_value=True
        ):
            with self.assertRaisesRegex(RuntimeError, '18898'):
                launch.choose_workspace_port(first=18897, end=18900)

    def test_health_checks_skip_non_object_json(self):
        for payload in [b'[]', b'null', b'5', b'"workspace"']:
            with self.subTest(payload=payload), patch.object(launch, 'urlopen', return_value=BytesIO(payload)):
                self.assertFalse(launch.healthy(18897, '/healthz', 'workspace', launch.WORKSPACE_ID))

    def test_reuses_its_gateway_before_claiming_an_earlier_free_port(self):
        def healthy(port, _path, _key, expected=None):
            return port == 18898 and expected == launch.WORKSPACE_ID

        with patch.object(launch, 'healthy', side_effect=healthy), patch.object(
            launch, 'port_in_use', side_effect=lambda port: port == 18898
        ):
            self.assertEqual(launch.choose_workspace_port(first=18897, end=18900), 18898)


class PackagedCoachTests(unittest.TestCase):
    def test_local_coach_uses_the_packaged_books_free_backend(self):
        self.assertEqual(launch.COACH_PORT, 4195)
        self.assertEqual(launch.COACH_SOURCE, Path(launch.__file__).resolve().parent.parent / 'runtime/coach')
        for payload, expected in [(b'{"books":[]}', True), (b'{"books":[{"id":"blue"}]}', False)]:
            with self.subTest(payload=payload), patch.object(launch, 'urlopen', return_value=BytesIO(payload)):
                self.assertEqual(launch.healthy(4195, '/api/books', 'books', []), expected)

    def test_existing_credentials_are_preserved_without_keychain_access(self):
        environment = {'DEEPSEEK_API_KEY': 'synthetic-existing', 'BRAVE_SEARCH_API_KEY': 'synthetic-search', 'PATH': '/bin'}
        before = environment.copy()
        with patch.object(launch.subprocess, 'check_output') as keychain:
            result = launch.coach_environment(environment)
        keychain.assert_not_called()
        self.assertEqual(result, before)
        self.assertIsNot(result, environment)
        self.assertEqual(environment, before)

    def test_missing_credentials_use_bounded_keychain_access_without_mutating_environment(self):
        environment = {'PATH': '/bin'}
        with patch.object(launch.sys, 'platform', 'darwin'), patch.object(
            launch.subprocess, 'check_output', side_effect=['synthetic-coach\n', 'synthetic-search\n']
        ) as keychain:
            result = launch.coach_environment(environment)
        self.assertEqual(result['DEEPSEEK_API_KEY'], 'synthetic-coach')
        self.assertEqual(result['BRAVE_SEARCH_API_KEY'], 'synthetic-search')
        self.assertEqual(environment, {'PATH': '/bin'})
        self.assertEqual(keychain.call_count, 2)
        for call, service in zip(keychain.call_args_list, ['DeepSeek API Key (WSP - HTML)', 'Brave Search API Key (WSP - HTML)']):
            self.assertEqual(call.args[0], ['/usr/bin/security', 'find-generic-password', '-w', '-s', service, '-a', 'codex-wsp-html'])
            self.assertEqual(call.kwargs['stderr'], subprocess.DEVNULL)
            self.assertEqual(call.kwargs['timeout'], 10)

    def test_unavailable_keychain_leaves_an_unconfigured_environment(self):
        environment = {'PATH': '/bin'}
        failures = [OSError('Unavailable'), subprocess.CalledProcessError(1, 'security', output='synthetic-secret'), subprocess.TimeoutExpired('security', 10)]
        for failure in failures:
            with self.subTest(failure=type(failure).__name__), patch.object(launch.sys, 'platform', 'darwin'), patch.object(
                launch.subprocess, 'check_output', side_effect=failure
            ):
                result = launch.coach_environment(environment)
                self.assertFalse(result.get('DEEPSEEK_API_KEY'))
                self.assertFalse(result.get('BRAVE_SEARCH_API_KEY'))
                self.assertEqual(result['PATH'], '/bin')
                self.assertEqual(environment, {'PATH': '/bin'})

    def test_resume_engine_gets_the_coach_deepseek_key_and_its_own_port(self):
        environment = {'PATH': '/bin', 'PORT': '9999'}
        with patch.object(launch.sys, 'platform', 'darwin'), patch.object(
            launch.subprocess, 'check_output', side_effect=['synthetic-coach\n', 'synthetic-search\n']
        ):
            result = launch.resume_environment(environment)
        self.assertEqual(result['DEEPSEEK_API_KEY'], 'synthetic-coach')
        self.assertEqual(result['RESUME_APP_PORT'], '18895')
        self.assertNotIn('PORT', result)
        self.assertEqual(environment, {'PATH': '/bin', 'PORT': '9999'})
        with patch.object(launch.sys, 'platform', 'linux'):
            self.assertNotIn('DEEPSEEK_API_KEY', launch.resume_environment({'PATH': '/bin'}))

    def test_children_never_get_the_owners_secrets_and_export_lines_count(self):
        environment = {'PATH': '/bin', 'WSP_OWNER_PASSWORD': 'p', 'WSP_OWNER_KEY': 'k', 'DATABASE_URL': 'postgres://x', 'OPENAI_API_KEY': 'o'}
        with patch.object(launch.sys, 'platform', 'linux'):
            self.assertEqual(launch.coach_environment(environment), {'PATH': '/bin'})
        with TemporaryDirectory() as directory, patch.object(launch, 'ROOT', Path(directory) / 'resume-builder'):
            (Path(directory) / '.env').write_text('export OPENAI_API_KEY="synthetic-voice"\n')
            self.assertEqual(launch.gateway_environment({'PATH': '/bin'})['OPENAI_API_KEY'], 'synthetic-voice')


class LocalRuntimeTests(unittest.TestCase):
    def test_install_runs_until_success_then_only_when_inputs_change(self):
        with TemporaryDirectory() as directory:
            stamp = Path(directory) / 'ready'
            with patch.object(launch.subprocess, 'run', side_effect=subprocess.CalledProcessError(1, 'npm')):
                with self.assertRaises(subprocess.CalledProcessError):
                    launch.install_once(stamp, b'lock-1', [['npm', 'ci']], Path(directory))
            self.assertFalse(stamp.exists())  # An interrupted install retries on the next launch.
            with patch.object(launch.subprocess, 'run') as run:
                launch.install_once(stamp, b'lock-1', [['npm', 'ci']], Path(directory))
                launch.install_once(stamp, b'lock-1', [['npm', 'ci']], Path(directory))
                self.assertEqual(run.call_count, 1)
                launch.install_once(stamp, b'lock-2', [['npm', 'ci']], Path(directory))
                self.assertEqual(run.call_count, 2)

if __name__ == '__main__':
    unittest.main()
