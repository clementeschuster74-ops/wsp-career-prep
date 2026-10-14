"""Runner safety checks; no Xcode builds or simulator operations."""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from types import SimpleNamespace
import check


class RunnerTests(unittest.TestCase):
    def test_busy_or_full_host_stops_before_simulator_discovery(self):
        for load, free in [(900, 50), (1, 7)]:
            with self.subTest(load=load, free=free), patch.object(check, 'run', return_value='apple-native') as run, \
                    patch.object(check.os, 'getloadavg', return_value=(load, load, load)), \
                    patch.object(check.os, 'cpu_count', return_value=10), \
                    patch.object(check.shutil, 'disk_usage', return_value=SimpleNamespace(free=free * 1024**3)):
                with self.assertRaisesRegex(RuntimeError, 'Host busy'):
                    check.main()
                self.assertEqual(run.call_args_list, [unittest.mock.call('git', 'branch', '--show-current')])

    def test_load_may_settle_between_destinations_but_disk_may_not(self):
        disk = SimpleNamespace(free=50 * 1024**3)
        with patch.object(check.os, 'cpu_count', return_value=10), patch.object(check.time, 'sleep') as sleep, \
                patch.object(check.shutil, 'disk_usage', return_value=disk), \
                patch.object(check.os, 'getloadavg', side_effect=[(240,) * 3, (5,) * 3]):
            check.capacity(wait=900)
            sleep.assert_called_once()
        with patch.object(check.os, 'getloadavg', return_value=(1,) * 3), patch.object(check.time, 'sleep') as sleep, \
                patch.object(check.shutil, 'disk_usage', return_value=SimpleNamespace(free=7 * 1024**3)):
            with self.assertRaisesRegex(RuntimeError, 'Host busy'):
                check.capacity(wait=900)
            sleep.assert_not_called()

    def test_wrong_branch_stops_before_capacity_or_build(self):
        with patch.object(check, 'run', return_value='career-workspace-release'), patch.object(check, 'capacity') as capacity:
            with self.assertRaisesRegex(RuntimeError, 'apple-native'):
                check.main()
            capacity.assert_not_called()

    def test_matrix_rejects_missing_ambiguous_or_unavailable_devices(self):
        devices = {'com.apple.CoreSimulator.SimRuntime.iOS-27-0': [
            {'name': name, 'isAvailable': True, 'deviceTypeIdentifier': name, 'udid': f'existing-{i}'}
            for i, name in enumerate(check.MATRIX)]}
        self.assertEqual(len(check.destinations(devices)), 4)
        devices[next(iter(devices))][0]['isAvailable'] = False
        with self.assertRaises(RuntimeError):
            check.destinations(devices)
        devices[next(iter(devices))][0]['isAvailable'] = True
        devices[next(iter(devices))].append(devices[next(iter(devices))][0])
        with self.assertRaises(RuntimeError):
            check.destinations(devices)

    def test_failed_build_cleans_only_the_created_simulator(self):
        import json
        devices = {'com.apple.CoreSimulator.SimRuntime.iOS-27-0': [
            {'name': name, 'isAvailable': True, 'deviceTypeIdentifier': name, 'udid': f'existing-{i}'}
            for i, name in enumerate(check.MATRIX)]}
        with tempfile.TemporaryDirectory() as tmp, patch.object(check, 'ROOT', Path(tmp)), \
                patch.object(check, 'capacity'), \
                patch.object(check, 'run', side_effect=['apple-native', json.dumps({'devices': devices}), 'owned-id']), \
                patch.object(check, 'test', side_effect=[None, RuntimeError('build failed')]), \
                patch.object(check.subprocess, 'run') as process:
            with self.assertRaisesRegex(RuntimeError, 'build failed'):
                check.main()
            self.assertEqual([call.args[0] for call in process.call_args_list], [
                ['xcrun', 'simctl', 'shutdown', 'owned-id'], ['xcrun', 'simctl', 'delete', 'owned-id']])


if __name__ == '__main__':
    unittest.main()
