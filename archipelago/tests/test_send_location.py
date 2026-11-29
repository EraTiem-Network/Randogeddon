"""The game server's console /send_location for a slot nobody is connected to (Lockageddon step 1): the probe in
send_location_probe.py drives Archipelago's own MultiServer, so this needs a release of it: AP_HOME names its directory
(the gateway image sets it to /opt/archipelago/0.6.8, where these tests run before the image is built). Without one the
test is skipped; see .docs/LOCKAGEDDON.md for how to run it on a machine that has only the release's source.

Run from the repository: python -m unittest discover -s archipelago/tests
"""
import os
import subprocess
import sys
import unittest

PROBE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "send_location_probe.py")
AP_HOME = os.environ.get("AP_HOME", "")


@unittest.skipUnless(os.path.isfile(os.path.join(AP_HOME, "MultiServer.py")),
                     "AP_HOME is not set to an Archipelago release's directory")
class SendLocationWithoutClientTest(unittest.TestCase):
    def test_probe(self):
        done = subprocess.run([sys.executable, PROBE], capture_output=True, text=True, timeout=300,
                              env={**os.environ, "AP_HOME": AP_HOME, "SKIP_REQUIREMENTS_UPDATE": "true"})
        lines = [line for line in done.stdout.splitlines() if line.startswith(("ok:", "FAILED:", "all checks"))]
        self.assertEqual(0, done.returncode, "\n".join(lines) + "\n" + done.stderr[-2000:])
        self.assertIn("all checks ok", lines)
        self.assertTrue(len([line for line in lines if line.startswith("ok:")]) >= 15, "\n".join(lines))


if __name__ == "__main__":
    unittest.main()
