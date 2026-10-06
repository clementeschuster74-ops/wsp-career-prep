import unittest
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


if __name__ == '__main__':
    unittest.main()
