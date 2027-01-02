"""A zygote: the game servers (or the logic runs) of one Archipelago release forked from one process that imported
Archipelago once.

The gateway starts one per release and kind, as Archipelago's user without the gateway's secrets, in the release's
directory. The kind is the module whose main each fork runs (--serve):

  game servers  `python zygote.py --serve serve --preload worlds`: serve.py's main, as `python serve.py <argv>` would
  the logic     `PYTHONHASHSEED=0 python zygote.py --serve logic_run --preload worlds --hash-seed 0 --what logic`:
                logic_run.py's main, as `python logic_run.py <argv>` would (a session's seed rebuilt up to the fill,
                then its questions answered on its standard input and output)

It imports that module and the modules named by --preload (Archipelago's own worlds: the expensive part, seconds and
some hundred MB; never an APWorld, whose code every session would be forked from: a fork adds its session's own,
own_worlds.py), moves everything it made into the permanent generation (`gc.freeze()`: the collector never touches those
objects again, so their pages stay shared with every fork instead of being copied at the first collection), and then
forks one for each request; what a fork changes in memory is its own.

The hash seed: Python's string hashes (and with them the order of a set of names) are fixed when the interpreter
starts, and a fork keeps its zygote's. The logic must rebuild a seed's worlds as Generate.py built them, with
PYTHONHASHSEED=0 (the gateway's WORLDS_HASH_SEED), so its zygote is started with it; --hash-seed names the seed it
must have been started with, and a zygote without it ends at once (exit code 2) instead of forking runs that would
build other worlds. The game servers' zygote has none (their dictionaries hold what clients send). --what names a
fork in the zygote's own lines ("game server" by default).

The protocol: one JSON object a line, UTF-8, on standard input (the gateway's requests) and standard output (the
zygote's messages). Anything else on standard output (a warning, a traceback: its errors go there too) is no message.

  request  {"op": "spawn", "id": <int>, "argv": [<str>...], "env": {<str>: <str>}, "cwd": <str>, "socket": <str>,
            "oom_score": <int>, "confine": <confine.py's spec or null>}
  message  {"event": "ready", "pid": <the zygote's pid>, "frozen": <objects frozen>,
            "hash_seed": <its PYTHONHASHSEED or null>}                                once its imports are done
           {"event": "spawned", "id": <int>, "pid": <the game server's pid>}           a request's fork
           {"event": "refused", "id": <int or null>, "error": <str>}                    a request it can't serve
           {"event": "exit", "pid": <pid>, "status": <int or null>}                     a game server's end

A spawn's child starts a session of its own (`setsid`: the gateway ends it and whatever it started by its process
group), raises its out-of-memory score to `oom_score`, takes exactly `env` as its environment, changes to `cwd`,
connects to the Unix socket `socket` (the gateway listens there, one per fork) and makes that connection its
standard input, output and errors; shuts itself in as `confine` says (confine.py: its session's files, its network;
null: not at all); then the module's main runs with `argv` (the arguments after the script). Its end is
Python's own (threads waited for, atexit handlers run: MultiServer's last save) and then `os._exit`, never a way back
into the zygote's loop. Its exit status: the code, or 128 plus the signal that ended it (as a shell says).

The zygote collects its children and says each end. It holds nothing a game server needs: a zygote that ends (a crash,
or the gateway gone: the end of its standard input) leaves them running on their own connections, whose end the
gateway then sees (with no status). Nothing ends them with it (no parent-death signal): the gateway ends them.
"""
import argparse
import atexit
import gc
import importlib
import json
import os
import select
import signal
import socket
import sys
import threading
import traceback

# How much of standard input is read at once
READ_SIZE = 65536
# The longest request line: one beyond is refused (its start), and the rest of it skipped
MAX_REQUEST = 1024 * 1024
# How often the children are looked at without a signal (one lost while the zygote was busy)
REAP_SECONDS = 1.0
# What a fork's standard streams take and give
ENCODING = "utf-8"
# What a fork is, in the zygote's own lines (--what)
FORK_NAME = "game server"
# The exit code of a zygote started without the hash seed it must have (--hash-seed)
WRONG_HASH_SEED_EXIT = 2


class Refused(Exception):
    """A request the zygote can't serve: its id (None: not read) and why."""

    def __init__(self, request_id, why: str):
        super().__init__(why)
        self.request_id = request_id


def send(message: dict) -> None:
    """[message] as one line on standard output, after whatever Python still had there (a warning's lines)."""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.flush()
        except (OSError, ValueError):
            pass
    data = (json.dumps(message, separators=(",", ":"), ensure_ascii=True) + "\n").encode("ascii")
    view = memoryview(data)
    while view:
        written = os.write(1, view)
        view = view[written:]


def exit_status(status: int):
    """A child's end as waitpid() gives it: its code, or 128 plus the signal that ended it; None: neither."""
    if os.WIFSIGNALED(status):
        return 128 + os.WTERMSIG(status)
    if os.WIFEXITED(status):
        return os.WEXITSTATUS(status)
    return None


def reap() -> None:
    """Every child that ended, collected and said."""
    while True:
        try:
            pid, status = os.waitpid(-1, os.WNOHANG)
        except ChildProcessError:
            return
        except InterruptedError:
            continue
        if pid == 0:
            return
        send({"event": "exit", "pid": pid, "status": exit_status(status)})


def text_list(value, name: str, request_id) -> list:
    if not isinstance(value, list) or not all(isinstance(item, str) and "\0" not in item for item in value):
        raise Refused(request_id, f"{name} is no list of texts")
    return value


def spawn_request(line: bytes) -> dict:
    """The spawn request on [line], checked: every field there and of its type."""
    try:
        request = json.loads(line)
    except ValueError as error:
        raise Refused(None, f"not JSON: {error}") from None
    if not isinstance(request, dict):
        raise Refused(None, "not an object")
    request_id = request.get("id")
    if not isinstance(request_id, int) or isinstance(request_id, bool):
        raise Refused(None, "no id")
    if request.get("op") != "spawn":
        raise Refused(request_id, f"unknown op {request.get('op')!r}")
    text_list(request.get("argv"), "argv", request_id)
    env = request.get("env")
    if not isinstance(env, dict) or not all(
            isinstance(key, str) and isinstance(value, str) and key and "=" not in key and "\0" not in key + value
            for key, value in env.items()):
        raise Refused(request_id, "env is no object of texts")
    for name in ("cwd", "socket"):
        if not isinstance(request.get(name), str) or not request[name] or "\0" in request[name]:
            raise Refused(request_id, f"no {name}")
    score = request.get("oom_score")
    if not isinstance(score, int) or isinstance(score, bool) or not -1000 <= score <= 1000:
        raise Refused(request_id, "oom_score is no number from -1000 to 1000")
    if not isinstance(request.get("confine"), (dict, type(None))):
        raise Refused(request_id, "confine is no object")
    return request


def raise_oom_score(score: int) -> None:
    """This process's out-of-memory score raised to [score] (raising needs no privilege); nothing where it can't be."""
    try:
        with open("/proc/self/oom_score_adj", "w") as file:
            file.write(str(score))
    except OSError:
        pass


def code_of(exit_code) -> int:
    """The exit code SystemExit([exit_code]) gives, as Python's own end gives it."""
    if exit_code is None:
        return 0
    if isinstance(exit_code, int):
        return exit_code
    try:
        print(exit_code, file=sys.stderr, flush=True)
    except (OSError, ValueError):
        pass
    return 1


def run_main(module) -> int:
    """[module]'s main, as Python runs a script: its exit code."""
    try:
        module.main()
        return 0
    except SystemExit as ended:
        return code_of(ended.code)
    except BaseException:
        traceback.print_exc()
        return 1


def end_child(code: int) -> None:
    """The fork's end, as Python's own: threads that aren't daemons waited for, atexit handlers run, streams
    flushed; then gone, never back into the zygote's loop."""
    try:
        threading._shutdown()
    except BaseException:
        pass
    try:
        atexit._run_exitfuncs()
    except BaseException:
        pass
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.flush()
        except BaseException:
            pass
    os._exit(code & 0xFF if isinstance(code, int) else 1)


def child_streams() -> None:
    """Python's standard streams on file descriptors 0, 1 and 2 anew: nothing of the zygote's buffers (the requests
    after this one, read ahead) is in them."""
    sys.stdin = sys.__stdin__ = open(0, "r", encoding=ENCODING, errors="replace", closefd=False)
    sys.stdout = sys.__stdout__ = open(1, "w", encoding=ENCODING, errors="backslashreplace", closefd=False,
                                       buffering=1)
    sys.stderr = sys.__stderr__ = open(2, "w", encoding=ENCODING, errors="backslashreplace", closefd=False,
                                       buffering=1)


def child(request: dict, serve, wakeup: tuple) -> None:
    """The fork: a game server (or a logic run) on its own connection (see the module's description). Never
    returns."""
    code = 1
    try:
        signal.set_wakeup_fd(-1)
        signal.signal(signal.SIGCHLD, signal.SIG_DFL)
        for fd in wakeup:
            os.close(fd)
        os.setsid()
        raise_oom_score(request["oom_score"])
        os.environ.clear()
        os.environ.update(request["env"])
        os.chdir(request["cwd"])
        connection = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        connection.connect(request["socket"])
        for fd in (0, 1, 2):
            os.dup2(connection.fileno(), fd)
        connection.close()
        child_streams()
        if request.get("confine") is not None:
            import confine
            confine.enter(request["confine"])
        sys.argv = [getattr(serve, "__file__", None) or serve.__name__ + ".py", *request["argv"]]
    except BaseException as error:
        # Before its connection (or while it was made) its errors still reach the zygote's output: one short line
        # (a write this short is never mixed into the zygote's own lines)
        why = " ".join(f"{type(error).__name__}: {error}".split())[:300]
        try:
            os.write(2, f"zygote: {FORK_NAME} {os.getpid()} not started: {why}\n".encode(ENCODING, "replace"))
        except OSError:
            pass
        end_child(code)
    code = run_main(serve)
    end_child(code)


def spawn(line: bytes, serve, wakeup: tuple) -> None:
    """One request: the fork made and said, or why not."""
    try:
        request = spawn_request(line)
    except Refused as refused:
        send({"event": "refused", "id": refused.request_id, "error": str(refused)})
        return
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.flush()
        except (OSError, ValueError):
            pass
    try:
        pid = os.fork()
    except OSError as error:
        send({"event": "refused", "id": request["id"], "error": f"fork: {error}"})
        return
    if pid == 0:
        child(request, serve, wakeup)
    send({"event": "spawned", "id": request["id"], "pid": pid})


def serve_requests(serve) -> None:
    """Forks one for each request on standard input and says each child's end, until the input ends."""
    wakeup = os.pipe()
    for fd in wakeup:
        os.set_blocking(fd, False)
    signal.set_wakeup_fd(wakeup[1], warn_on_full_buffer=False)
    signal.signal(signal.SIGCHLD, lambda signum, frame: None)
    pending = b""
    skipping = False
    while True:
        reap()
        ready, _, _ = select.select([0, wakeup[0]], [], [], REAP_SECONDS)
        if wakeup[0] in ready:
            try:
                while os.read(wakeup[0], 512):
                    pass
            except BlockingIOError:
                pass
        if 0 not in ready:
            continue
        data = os.read(0, READ_SIZE)
        if not data:
            return
        pending += data
        while b"\n" in pending:
            line, pending = pending.split(b"\n", 1)
            if skipping:
                skipping = False
            elif line.strip():
                spawn(line, serve, wakeup)
        if len(pending) > MAX_REQUEST:
            if not skipping:
                send({"event": "refused", "id": None, "error": f"a request longer than {MAX_REQUEST} bytes"})
            pending = b""
            skipping = True


def parse_args(argv=None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Forks the game servers (or the logic runs) of one Archipelago "
                                                 "release.")
    parser.add_argument("--serve", default="serve",
                        help="the module whose main runs in each fork: serve (serve.py's) or logic_run"
                             " (logic_run.py's)")
    parser.add_argument("--preload", action="append", default=[], help="a module imported before the forks")
    parser.add_argument("--hash-seed", default=None,
                        help="the PYTHONHASHSEED the zygote must have been started with (its forks inherit it)")
    parser.add_argument("--what", default=FORK_NAME, help="what a fork is, in the zygote's own lines")
    return parser.parse_args(argv)


def hash_seed_problem(wanted) -> str:
    """Why this interpreter's hash seed isn't [wanted] (None: any will do); None: it is."""
    if wanted is None:
        return None
    seed = os.environ.get("PYTHONHASHSEED")
    if seed != wanted:
        return f"started with PYTHONHASHSEED={seed}, not {wanted}"
    if wanted == "0" and sys.flags.hash_randomization:
        return "its string hashes are random although PYTHONHASHSEED=0"
    return None


def main(argv=None) -> None:
    global FORK_NAME
    args = parse_args(argv)
    FORK_NAME = args.what
    # The hash seed is fixed when the interpreter starts: a fork can't change it, so a wrong one ends the zygote
    problem = hash_seed_problem(args.hash_seed)
    if problem is not None:
        print(f"zygote: {problem}: its forks would build other worlds", file=sys.stderr, flush=True)
        raise SystemExit(WRONG_HASH_SEED_EXIT)
    # The release's directory (the working one) last on the path, after Python's own modules, as randogeddon.pth puts
    # it in the image: serve.py, logic_run.py, MultiServer and the worlds are found there
    if os.getcwd() not in sys.path:
        sys.path.append(os.getcwd())
    serve = importlib.import_module(args.serve)
    for name in args.preload:
        if name == "worlds":
            import own_worlds
            own_worlds.bundled()
        else:
            importlib.import_module(name)
    # Archipelago writes its settings (host.yaml, every session's) again as it ends: a fork doesn't
    if "settings" in sys.modules:
        sys.modules["settings"].skip_autosave = True
    gc.collect()
    gc.freeze()
    send({"event": "ready", "pid": os.getpid(), "frozen": gc.get_freeze_count(),
          "hash_seed": os.environ.get("PYTHONHASHSEED")})
    try:
        serve_requests(serve)
    except BrokenPipeError:
        # The gateway is gone: so is the zygote, its children run on
        pass


if __name__ == "__main__":
    main()
