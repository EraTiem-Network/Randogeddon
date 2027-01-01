"""confine.py for real: each case in a process of its own that shuts itself in, then tries what it may and may not."""
import json
import os
import platform
import socket
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

CONFINE = str(Path(__file__).resolve().parents[1] / "confine.py")
LINUX = sys.platform == "linux" and platform.machine() in ("x86_64", "aarch64")

if LINUX:
    sys.path.insert(0, str(Path(CONFINE).parent))
    import confine
ABI = confine.abi() if LINUX else 0


@unittest.skipUnless(LINUX, "Linux only")
class ConfineTest(unittest.TestCase):
    def setUp(self):
        # Under /tmp: only what the spec names is there
        folder = tempfile.TemporaryDirectory(dir="/tmp")
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        for name in ("own", "other"):
            (self.root / name).mkdir()
            (self.root / name / "save").write_text(name)

    def run_in(self, code: str, network: str = "none", read: tuple = (), logs: tuple = ()) -> list:
        """What [code] prints (each tried() an OK or an error's name), shut in with only `own` to write."""
        helper = ("import os, socket, subprocess\n"
                  "def tried(what):\n"
                  "    try: what(); print('OK')\n"
                  "    except OSError as error: print(type(error).__name__)\n")
        spec = {"write": [str(self.root / "own")], "read": [str(self.root / name) for name in read],
                "logs": [str(self.root / name) for name in logs], "network": network}
        command = [sys.executable, "-I", "-S", CONFINE, json.dumps(spec), sys.executable, "-c", helper + code,
                   str(self.root)]
        done = subprocess.run(command, capture_output=True, text=True, timeout=30)
        self.assertEqual("", done.stderr)
        self.assertEqual(0, done.returncode)
        return done.stdout.split()

    @unittest.skipUnless(ABI, "this kernel has no Landlock")
    def test_only_its_own_folder(self):
        code = ("import sys; root = sys.argv[1]\n"
                "tried(lambda: open(root + '/own/save').read())\n"
                "tried(lambda: open(root + '/own/new', 'w').write('x'))\n"
                "tried(lambda: os.replace(root + '/own/new', root + '/own/save'))\n"
                "tried(lambda: open(root + '/other/save').read())\n"
                "tried(lambda: open(root + '/other/new', 'w'))\n"
                "tried(lambda: os.listdir('/tmp'))\n"
                "tried(lambda: open('/var/tmp/randogeddon-x', 'w'))\n"
                "tried(lambda: open('/dev/null', 'w'))\n"
                "tried(lambda: open('/etc/passwd').read())\n")
        no = "PermissionError"
        self.assertEqual(["OK", "OK", "OK", no, no, no, no, "OK", "OK"], self.run_in(code))
        # What it only reads
        code = ("import sys; root = sys.argv[1]\n"
                "tried(lambda: open(root + '/other/save').read())\n"
                "tried(lambda: open(root + '/other/save', 'a'))\n")
        self.assertEqual(["OK", no], self.run_in(code, read=("other",)))

    @unittest.skipUnless(ABI, "this kernel has no Landlock")
    def test_logs_are_written_and_not_read(self):
        code = ("import sys; logs = sys.argv[1] + '/other'\n"
                "tried(lambda: open(logs + '/new', 'w').write('x'))\n"
                "tried(lambda: os.listdir(logs))\n"
                "tried(lambda: open(logs + '/save').read())\n")
        self.assertEqual(["OK", "OK", "PermissionError"], self.run_in(code, logs=("other",)))

    @unittest.skipUnless(ABI, "this kernel has no Landlock")
    def test_logs_in_a_readable_folder_start_nothing(self):
        (self.root / "link").symlink_to(self.root / "other")
        for logs in ("other", "link"):
            spec = {"read": [str(self.root)], "logs": [str(self.root / logs)]}
            done = subprocess.run([sys.executable, "-I", "-S", CONFINE, json.dumps(spec), "echo", "started"],
                                  capture_output=True, text=True, timeout=30)
            self.assertNotEqual(0, done.returncode)
            self.assertEqual("", done.stdout)
            self.assertIn("would be readable", done.stderr)

    @unittest.skipUnless(ABI, "this kernel has no Landlock")
    def test_no_other_process(self):
        other = subprocess.Popen(["sleep", "30"], env={"SECRET": "x"})
        self.addCleanup(other.wait)
        self.addCleanup(other.kill)
        code = (f"tried(lambda: open('/proc/{other.pid}/environ').read())\n"
                f"tried(lambda: open('/proc/{other.pid}/mem', 'rb'))\n"
                "tried(lambda: open('/proc/self/environ').read())\n")
        self.assertEqual(["PermissionError", "PermissionError", "OK"], self.run_in(code))

    @unittest.skipUnless(ABI >= 6, "this kernel's Landlock has no scopes")
    def test_no_signal_to_another_process(self):
        other = subprocess.Popen(["sleep", "30"])
        self.addCleanup(other.wait)
        self.addCleanup(other.kill)
        code = (f"tried(lambda: os.kill({other.pid}, 15))\n"
                "own = subprocess.Popen(['sleep', '30']); tried(lambda: own.kill()); own.wait()\n")
        self.assertEqual(["PermissionError", "OK"], self.run_in(code))

    def listening(self) -> int:
        server = socket.create_server(("127.0.0.1", 0))
        self.addCleanup(server.close)
        return server.getsockname()[1]

    def test_no_network(self):
        code = ("tried(lambda: socket.socket(socket.AF_INET, socket.SOCK_STREAM))\n"
                "tried(lambda: socket.socket(socket.AF_INET6, socket.SOCK_DGRAM))\n"
                "tried(lambda: socket.socket(socket.AF_UNIX, socket.SOCK_STREAM))\n"
                "tried(socket.socketpair)\n"
                "tried(lambda: subprocess.run(['true'], check=True))\n")
        self.assertEqual(["PermissionError", "PermissionError", "OK", "OK", "OK"], self.run_in(code))

    def test_a_game_server_takes_connections_and_opens_none(self):
        port = self.listening()
        with socket.create_server(("127.0.0.1", 0)) as free:
            own = free.getsockname()[1]
        code = (f"tried(lambda: socket.create_server(('0.0.0.0', {own})))\n"
                f"tried(lambda: socket.create_connection(('127.0.0.1', {port})))\n"
                "s = socket.socket()\n"
                f"tried(lambda: s.sendto(b'x', socket.MSG_FASTOPEN, ('127.0.0.1', {port})))\n"
                "tried(lambda: socket.socket(socket.AF_INET, socket.SOCK_DGRAM))\n"
                "tried(lambda: socket.socket(socket.AF_INET, socket.SOCK_STREAM, 262))\n")
        no = "PermissionError"
        self.assertEqual(["OK", no, no, no, no], self.run_in(code, f"serve:{own}"))

    def test_poptracker_reaches_its_port_alone(self):
        port, other = self.listening(), self.listening()
        code = (f"tried(lambda: socket.create_connection(('127.0.0.1', {port})))\n"
                f"tried(lambda: socket.create_connection(('127.0.0.1', {other})))\n"
                "tried(lambda: socket.socket().listen())\n")
        # The port is Landlock's, from ABI 4 on
        second = "PermissionError" if ABI >= 4 else "OK"
        self.assertEqual(["OK", second, "PermissionError"], self.run_in(code, f"connect:{port}"))

    def test_the_web_is_its_ports_and_dns(self):
        port = self.listening()
        code = ("tried(lambda: socket.socket(socket.AF_INET, socket.SOCK_DGRAM).sendto(b'x', ('127.0.0.1', 53)))\n"
                f"tried(lambda: socket.create_connection(('127.0.0.1', {port})))\n"
                "tried(lambda: socket.create_connection(('127.0.0.1', 443)))\n"
                "tried(lambda: socket.socket().listen())\n")
        no = "PermissionError"
        self.assertEqual(["OK", no if ABI >= 4 else "OK", "ConnectionRefusedError", no], self.run_in(code, "web"))

    def test_it_only_gets_tighter(self):
        # A zygote's fork: shut in again, as its request says
        spec = {"write": [str(self.root / "own")], "network": "none"}
        scripts = str(Path(CONFINE).parent)
        code = (f"import sys; sys.path.insert(0, {scripts!r}); import confine\n"
                "tried(lambda: socket.socket())\n"
                f"confine.enter({spec!r})\n"
                "tried(lambda: socket.socket())\n")
        self.assertEqual(["OK", "PermissionError"], self.run_in(code, "forks", read=(scripts,)))

    def test_a_wrong_spec_starts_nothing(self):
        for spec in ('{"network": "all"}', '{"network": "serve"}', "{"):
            done = subprocess.run([sys.executable, CONFINE, spec, "echo", "started"], capture_output=True, text=True)
            self.assertNotEqual(0, done.returncode)
            self.assertEqual("", done.stdout)


if __name__ == "__main__":
    unittest.main()
