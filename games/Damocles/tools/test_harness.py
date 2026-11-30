"""Offline checks of the route harness (no emulator)."""
import os
import unittest
from unittest.mock import Mock, patch

import replay_trace
import routes
import write_audit
from route_runtime import configure, delta, signed32, word


class RuntimeTests(unittest.TestCase):
    def test_counters_wrap_and_sign(self):
        self.assertEqual(delta(2, 65534), 4)
        self.assertEqual(signed32(0xffffc248), -15800)

    def test_reads_fail_closed(self):
        g = Mock()
        g.cmd.return_value = '0x7ae8:\t0x0059'
        self.assertEqual(word(g, 0x7ae8), 89)
        g.cmd.return_value = '0x7ae8: Cannot access memory'
        with self.assertRaises(RuntimeError):
            word(g, 0x7ae8)

    def test_never_the_users_instance(self):
        with patch.dict(os.environ, {'INSTANCE': 'default', 'FSUAE_ARM': 'x'}, clear=True):
            with self.assertRaises(ValueError):
                configure()
        with patch.dict(os.environ, {'FSUAE_ARM': 'x'}, clear=True):
            configure()
            self.assertEqual(os.environ['INSTANCE'], 'route')
            self.assertEqual(os.environ['DETERMINISTIC'], '1')
        with patch.dict(os.environ, {'AMIGA_SETUP': 'a1200-030', 'FSUAE_ARM': 'x'}, clear=True):
            configure()
            self.assertEqual(os.environ['DETERMINISTIC'], '0')


class RouteTests(unittest.TestCase):
    def test_named_and_custom_routes(self):
        with patch.dict(os.environ, {'ROUTE': 'opening'}, clear=True):
            self.assertEqual(routes.selected()[:3], ('opening', False, None))
        with patch.dict(os.environ, {'ROUTE': '10:,20:JOY2_UP+JOY2_RIGHT'}, clear=True):
            self.assertEqual(routes.selected(),
                             ('custom', True, None, [(10, []), (20, ['JOY2_UP', 'JOY2_RIGHT'])]))
        with patch.dict(os.environ, {'ROUTE': '0:'}, clear=True), self.assertRaises(ValueError):
            routes.selected()


class ReplayCompareTests(unittest.TestCase):
    def trace(self, poses):
        records = [dict(passes=600 + i, replay=1, pointer=i, pose=p, field=i)
                   for i, p in enumerate(poses)]
        records.append(dict(passes=600 + len(poses), replay=0, pointer=0, pose=[9], field=99))
        return dict(records=records, landed_record=len(poses))

    def test_identical_and_first_difference(self):
        a = self.trace([[1], [2], [3]])
        self.assertIsNone(replay_trace.compare(a, self.trace([[1], [2], [3]])))
        self.assertIn('first differing pass 601', replay_trace.compare(a, self.trace([[1], [5], [3]])))
        self.assertIn('replayed passes differ', replay_trace.compare(a, self.trace([[1], [2]])))


class WriteAuditTests(unittest.TestCase):
    def decode(self, code, pc=0x4f4b0):
        return next(write_audit.decoder().disasm(bytes.fromhex(code), pc))

    def test_stores_and_destinations(self):
        width, dest = write_audit.store(self.decode('33fc8aa00004f316'))   # move.w #$8aa0,$4f316
        self.assertEqual((width, write_audit.ea(dest, [0] * 16, width)), (2, 0x4f316))
        self.assertIsNone(write_audit.store(self.decode('4a790004f316')))          # tst.w $4f316
        regs = [0] * 16
        regs[8] = 0x42c00                                                  # a0
        width, dest = write_audit.store(self.decode('2140000a'))           # move.l d0,10(a0)
        self.assertEqual(write_audit.ea(dest, regs, width), 0x42c0a)

    def test_ranges(self):
        self.assertEqual(write_audit.ranges({3, 1, 2, 7}), [(1, 4), (7, 8)])


if __name__ == '__main__':
    unittest.main()
