"""zygote.py without Archipelago: a stand-in for serve.py's module (its main says what it was given, echoes its console
and ends with the code it is told) forked from a real zygote process, through the zygote's protocol, onto a Unix
socket the test listens on as the gateway does. Linux only (fork, /proc).

Run from the repository: python -m unittest discover -s archipelago/tests
"""
import json
import os
import select
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ZYGOTE = os.path.join(HERE, "zygote.py")

# serve.py's stand-in: what it was given, then its console until the end it is told
STAND_IN = r'''
import atexit
import gc
import os
import sys


def main():
    atexit.register(lambda: print("atexit ran", flush=True))
    print("serving " + " ".join(sys.argv[1:]), flush=True)
    print("frozen %d" % gc.get_freeze_count(), flush=True)
    print("env " + ",".join(sorted(os.environ)), flush=True)
    print("cwd " + os.getcwd(), flush=True)
    print("own session %s" % (os.getsid(0) == os.getpid()), flush=True)
    with open("/proc/self/oom_score_adj") as file:
        print("oom " + file.read().strip(), flush=True)
    while True:
        line = sys.stdin.readline()
        if not line:
            return
        line = line.strip()
        print("console: " + line, flush=True)
        if line.startswith("exit "):
            raise SystemExit(int(line[5:]))
        if line == "fail":
            raise RuntimeError("a world's error")
'''

WAIT = 15.0


class Lines:
    """The lines read from file descriptor [fd], each waited for a few seconds at most."""

    def __init__(self, fd: int):
        self.fd = fd
        self.buffer = b""

    def next(self, seconds: float = WAIT) -> str:
        deadline = time.monotonic() + seconds
        while b"\n" not in self.buffer:
            left = deadline - time.monotonic()
            if left <= 0:
                raise AssertionError(f"no line within {seconds} s; read so far: {self.buffer!r}")
            ready, _, _ = select.select([self.fd], [], [], left)
            if ready:
                data = os.read(self.fd, 65536)
                if not data:
                    raise EOFError(self.buffer.decode(errors="replace"))
                self.buffer += data
        line, self.buffer = self.buffer.split(b"\n", 1)
        return line.decode()

    def rest(self, seconds: float = WAIT) -> list:
        """Every line up to the end."""
        lines = []
        while True:
            try:
                lines.append(self.next(seconds))
            except EOFError as ended:
                if str(ended):
                    lines.append(str(ended))
                return lines


@unittest.skipUnless(sys.platform.startswith("linux"), "the zygote forks: Linux only (as in the image)")
class ZygoteTest(unittest.TestCase):

    def setUp(self):
        # Short: a Unix socket's path has at most 107 bytes
        self.dir = tempfile.mkdtemp(prefix="rg-zygote-")
        self.session = os.path.join(self.dir, "session")
        os.mkdir(self.session)
        with open(os.path.join(self.dir, "stand_in_serve.py"), "w") as file:
            file.write(STAND_IN)
        self.children = []
        self.zygote = subprocess.Popen([sys.executable, ZYGOTE, "--serve", "stand_in_serve"], cwd=self.dir,
                                       stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        self.out = Lines(self.zygote.stdout.fileno())
        self.other = []
        self.ready = self.event("ready")

    def tearDown(self):
        for pid in self.children:
            for kill in (os.killpg, os.kill):
                try:
                    kill(pid, signal.SIGKILL)
                except OSError:
                    pass
        if self.zygote.poll() is None:
            self.zygote.kill()
        self.zygote.wait(WAIT)
        for stream in (self.zygote.stdin, self.zygote.stdout):
            try:
                stream.close()
            except OSError:
                pass
        shutil.rmtree(self.dir, ignore_errors=True)

    def event(self, name: str) -> dict:
        """The zygote's next message [name]; other lines are kept in self.other."""
        while True:
            line = self.out.next()
            try:
                message = json.loads(line)
            except ValueError:
                self.other.append(line)
                continue
            if isinstance(message, dict) and message.get("event") == name:
                return message
            self.other.append(line)

    def write(self, line: bytes) -> None:
        self.zygote.stdin.write(line + b"\n")
        self.zygote.stdin.flush()

    def listen(self, name: str = "console") -> socket.socket:
        server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        path = os.path.join(self.dir, name)
        server.bind(path)
        server.listen(1)
        server.settimeout(WAIT)
        self.addCleanup(server.close)
        return server

    def spawn(self, request_id: int, server: socket.socket, **fields) -> tuple:
        """A game server forked for request [request_id] onto [server]: its pid, its connection and its lines."""
        request = {"op": "spawn", "id": request_id, "argv": ["AP_1.zip", "--port", "38282"],
                   "env": {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "AP_POINT_HINTS": "false"},
                   "cwd": self.session, "socket": server.getsockname(), "oom_score": 800, **fields}
        self.write(json.dumps(request).encode())
        spawned = self.event("spawned")
        self.assertEqual(request_id, spawned["id"])
        pid = spawned["pid"]
        self.children.append(pid)
        connection, _ = server.accept()
        self.addCleanup(connection.close)
        return pid, connection, Lines(connection.fileno())

    def test_a_spawned_game_server_runs_on_its_socket_and_its_end_is_said(self):
        self.assertEqual(self.zygote.pid, self.ready["pid"])
        # Everything imported before the forks is frozen: its pages stay shared
        self.assertGreater(self.ready["frozen"], 0)
        pid, connection, lines = self.spawn(1, self.listen())
        self.assertEqual("serving AP_1.zip --port 38282", lines.next())
        self.assertGreater(int(lines.next().split()[1]), 0)
        # Exactly the environment it was given, in the directory it was given, a session of its own
        self.assertEqual("env AP_POINT_HINTS,PATH", lines.next())
        self.assertEqual("cwd " + self.session, lines.next())
        self.assertEqual("own session True", lines.next())
        # Raised (or higher already, where the tests run with a higher score)
        self.assertGreaterEqual(int(lines.next().split()[1]), 800)
        connection.sendall(b"/players\nexit 5\n")
        self.assertEqual(["console: /players", "console: exit 5", "atexit ran"], lines.rest())
        self.assertEqual({"event": "exit", "pid": pid, "status": 5}, self.event("exit"))

    def test_an_error_in_main_is_its_traceback_and_code_1(self):
        pid, connection, lines = self.spawn(2, self.listen())
        connection.sendall(b"fail\n")
        rest = "\n".join(lines.rest())
        self.assertIn("RuntimeError: a world's error", rest)
        self.assertEqual(1, self.event("exit")["status"])

    def test_a_killed_game_server_ends_with_the_signal(self):
        pid, connection, lines = self.spawn(3, self.listen())
        lines.next()
        os.killpg(pid, signal.SIGKILL)
        self.assertEqual({"event": "exit", "pid": pid, "status": 128 + signal.SIGKILL}, self.event("exit"))

    def test_several_run_at_once(self):
        first = self.spawn(4, self.listen("one"))
        second = self.spawn(5, self.listen("two"))
        self.assertNotEqual(first[0], second[0])
        for pid, connection, lines in (first, second):
            connection.sendall(b"exit 0\n")
            self.assertIn("console: exit 0", lines.rest())
        ends = {self.event("exit")["pid"], self.event("exit")["pid"]}
        self.assertEqual({first[0], second[0]}, ends)

    def test_bad_requests_are_refused_and_the_zygote_goes_on(self):
        self.write(b"not json")
        self.assertIsNone(self.event("refused")["id"])
        self.write(json.dumps({"op": "spawn", "id": 7}).encode())
        self.assertEqual(7, self.event("refused")["id"])
        self.write(json.dumps({"op": "exec", "id": 8}).encode())
        self.assertEqual(8, self.event("refused")["id"])
        self.write(json.dumps({"op": "spawn", "id": 9, "argv": ["x"], "env": {"A=B": "c"}, "cwd": self.session,
                               "socket": "/nowhere", "oom_score": 800}).encode())
        self.assertEqual(9, self.event("refused")["id"])
        pid, connection, lines = self.spawn(10, self.listen())
        self.assertTrue(lines.next().startswith("serving "))

    def test_one_that_cant_connect_ends_and_says_why_on_the_zygotes_output(self):
        self.write(json.dumps({"op": "spawn", "id": 11, "argv": [], "env": {}, "cwd": self.session,
                               "socket": os.path.join(self.dir, "nobody-listens"), "oom_score": 800}).encode())
        pid = self.event("spawned")["pid"]
        self.children.append(pid)
        self.assertEqual({"event": "exit", "pid": pid, "status": 1}, self.event("exit"))
        self.assertTrue(any(f"game server {pid} not started" in line for line in self.other), self.other)

    def test_the_zygotes_end_leaves_its_game_servers_running(self):
        pid, connection, lines = self.spawn(12, self.listen())
        lines.next()
        # The gateway gone: its input ends, and so does the zygote
        self.zygote.stdin.close()
        self.assertEqual(0, self.zygote.wait(WAIT))
        # Its game server runs on, on its own connection
        connection.sendall(b"still there\n")
        while True:
            line = lines.next()
            if line.startswith("console: "):
                break
        self.assertEqual("console: still there", line)
        connection.sendall(b"exit 0\n")
        self.assertIn("atexit ran", lines.rest())

    def test_a_killed_zygote_leaves_its_game_servers_running(self):
        pid, connection, lines = self.spawn(13, self.listen())
        lines.next()
        self.zygote.kill()
        self.zygote.wait(WAIT)
        connection.sendall(b"exit 0\n")
        self.assertIn("console: exit 0", lines.rest())


if __name__ == "__main__":
    unittest.main()
