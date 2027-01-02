"""serve.py without Archipelago: a stand-in MultiServer whose Context loads and writes its save as Archipelago 0.6.8's
does (MultiServer.py: Context.init_save, _save, set_save), and tells everyone of a client's joining, new tags and
leaving as it does (on_client_joined, process_client_cmd's ConnectUpdate, on_client_left). Randogeddon's own
connections are tried with Archipelago's own MultiServer too, where there is one (AP_HOME names its directory, as in
the gateway's image; else that test is skipped).

Run from the repository: python -m unittest discover -s archipelago/tests
"""
import asyncio
import io
import json
import logging
import os
import pickle
import subprocess
import sys
import tempfile
import types
import unittest
import zlib
from contextlib import redirect_stdout

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, HERE)


def stub_multiserver() -> types.ModuleType:
    multiserver = types.ModuleType("MultiServer")
    utils = types.ModuleType("Utils")
    utils.handlers = []

    def init_logging(name, **_):
        root = logging.getLogger()
        for handler in root.handlers[:]:
            root.removeHandler(handler)
        handler = logging.StreamHandler(io.StringIO())
        utils.handlers.append(handler)
        root.addHandler(handler)
        root.setLevel(logging.INFO)

    utils.init_logging = init_logging
    multiserver.Utils = utils
    multiserver.restricted_loads = pickle.loads

    class Context:
        def __init__(self, save_filename, connect_names="seed"):
            self.save_filename = save_filename
            self.connect_names = connect_names
            self.logger = logging.getLogger("stub-server")
            self.started = 0
            self.data = None
            self.password = None
            self.server_password = "admin"
            self.item_cheat = True
            self.fail_save = False
            self.told = []
            self.client_game_state = {}
            self.client_connection_timers = {}

        # As Archipelago's: a text to every client, its PrintJSON's arguments beside it
        def broadcast_text_all(self, text, additional_arguments={}):
            self.told.append({"text": text, **additional_arguments})

        def _load_world_data(self):
            self.told.append("the worlds' data")

        # As Archipelago's: a save it can't read is logged, and it goes on with an empty game
        def init_save(self, enabled=True):
            self.saving = enabled
            if self.saving:
                try:
                    with open(self.save_filename, "rb") as f:
                        self.set_save(multiserver.restricted_loads(zlib.decompress(f.read())))
                except FileNotFoundError:
                    pass
                except Exception as e:
                    self.logger.debug(e)
                self._start_async_saving()

        def _start_async_saving(self, atexit_save=True):
            self.started += 1

        def set_save(self, savedata):
            if self.connect_names != savedata["connect_names"]:
                raise Exception("This savegame does not appear to match the loaded multiworld.")
            self.data = savedata
            self.item_cheat = savedata["game_options"].get("item_cheat", True)

        def get_save(self):
            if self.fail_save:
                raise RuntimeError("can't make the save")
            return {"connect_names": self.connect_names,
                    "game_options": {"password": self.password, "server_password": self.server_password}}

        def _save(self, exit_save=False):
            try:
                encoded = pickle.dumps(self.get_save())
                with open(self.save_filename, "wb") as f:
                    f.write(zlib.compress(encoded))
            except Exception:
                return False
            return True

    class ClientMessageProcessor:
        commands = {}

    class ServerCommandProcessor:
        commands = {}

    # As Archipelago's, cut to what is asked of it: each call kept, with the locations as given
    multiserver.registered = []

    def register_location_checks(ctx, team, slot, locations, count_activity=True):
        multiserver.registered.append((team, slot, list(locations)))

    # As Archipelago's, cut to what serve.py changes: the slot's status and connection time, and what everyone is told.
    # Each looks the others up in the module at each call, as MultiServer.py does
    async def on_client_joined(ctx, client):
        if ctx.client_game_state.get((client.team, client.slot), "unknown") == "unknown":
            ctx.client_game_state[client.team, client.slot] = "connected"
        ctx.broadcast_text_all(
            f"Player{client.slot} (Team #{client.team + 1}) tracking Game has joined. Client(0.5.1), {client.tags}.",
            {"type": "Join", "team": client.team, "slot": client.slot, "tags": client.tags})
        ctx.client_connection_timers[client.team, client.slot] = "joined"

    async def on_client_left(ctx, client):
        ctx.client_game_state[client.team, client.slot] = "unknown"
        ctx.client_connection_timers[client.team, client.slot] = "left"
        ctx.broadcast_text_all(
            f"Player{client.slot} (Team #{client.team + 1}) has stopped tracking the game. {client.tags}.",
            {"type": "Part", "team": client.team, "slot": client.slot})

    async def on_client_disconnected(ctx, client):
        if client.auth:
            await multiserver.on_client_left(ctx, client)

    async def process_client_cmd(ctx, client, args):
        cmd = args.get("cmd")
        if cmd == "Connect" and not client.auth:
            client.auth = True
            await multiserver.on_client_joined(ctx, client)
        elif cmd == "ConnectUpdate" and set(args["tags"]) != set(client.tags):
            old, client.tags = client.tags, args["tags"]
            ctx.broadcast_text_all(
                f"Player{client.slot} (Team #{client.team + 1}) has changed tags from {old} to {client.tags}.",
                {"type": "TagsChanged", "team": client.team, "slot": client.slot, "tags": client.tags})
        elif cmd == "Say":
            ctx.broadcast_text_all(f"Player{client.slot}: {args['text']}",
                                   {"type": "Chat", "team": client.team, "slot": client.slot, "message": args["text"]})

    multiserver.Context = Context
    multiserver.ClientMessageProcessor = ClientMessageProcessor
    multiserver.ServerCommandProcessor = ServerCommandProcessor
    multiserver.register_location_checks = register_location_checks
    multiserver.on_client_joined = on_client_joined
    multiserver.on_client_left = on_client_left
    multiserver.on_client_disconnected = on_client_disconnected
    multiserver.process_client_cmd = process_client_cmd
    return multiserver


MULTISERVER = stub_multiserver()
sys.modules["MultiServer"] = MULTISERVER
import serve  # noqa: E402

serve.install()
serve.ROOM_PASSWORD = "room-secret"


def save_bytes(connect_names="seed") -> bytes:
    return zlib.compress(pickle.dumps({"connect_names": connect_names, "game_options": {"item_cheat": True}}))


class SaveTest(unittest.TestCase):
    """A7: a save that can't be read is kept and not started over; a readable one is backed up; saves are whole."""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.dir.name, "AP_1.apsave")

    def tearDown(self):
        self.dir.cleanup()

    def files(self) -> list:
        return sorted(os.listdir(self.dir.name))

    def test_a_readable_save_is_loaded_and_backed_up(self):
        with open(self.path, "wb") as f:
            f.write(save_bytes())
        ctx = MULTISERVER.Context(self.path)
        ctx.init_save(True)
        self.assertIsNotNone(ctx.data)
        self.assertEqual(1, ctx.started)
        self.assertEqual(["AP_1.apsave", "AP_1.apsave.bak"], self.files())
        with open(self.path + ".bak", "rb") as f:
            self.assertEqual(save_bytes(), f.read())
        self.assertEqual("room-secret", ctx.password)
        self.assertIsNone(ctx.server_password)
        self.assertFalse(ctx.item_cheat)

    def test_no_save_starts_a_new_game(self):
        ctx = MULTISERVER.Context(self.path)
        ctx.init_save(True)
        self.assertEqual(1, ctx.started)
        self.assertEqual([], self.files())

    def refused(self, ctx) -> str:
        output = io.StringIO()
        with redirect_stdout(output), self.assertRaises(SystemExit) as ended:
            ctx.init_save(True)
        self.assertEqual(serve.SAVE_PROBLEM_EXIT, ended.exception.code)
        self.assertEqual(0, ctx.started)
        return output.getvalue().strip().splitlines()[-1]

    def test_an_unreadable_save_is_kept_and_not_started_over(self):
        with open(self.path, "wb") as f:
            f.write(b"cut off")
        line = self.refused(MULTISERVER.Context(self.path))
        self.assertTrue(line.startswith("[randogeddon-save] The save AP_1.apsave can't be read ("), line)
        self.assertIn("kept as it is and as AP_1.apsave.broken-", line)
        self.assertIn("not starting a new game over it", line)
        with open(self.path, "rb") as f:
            self.assertEqual(b"cut off", f.read())
        broken = [name for name in self.files() if ".broken-" in name]
        self.assertEqual(1, len(broken))
        # The next start: the same bytes, no second copy
        self.refused(MULTISERVER.Context(self.path))
        self.assertEqual(broken, [name for name in self.files() if ".broken-" in name])

    def test_another_seeds_save_is_refused_too(self):
        with open(self.path, "wb") as f:
            f.write(save_bytes("another"))
        line = self.refused(MULTISERVER.Context(self.path))
        self.assertIn("does not appear to match", line)

    def test_the_last_starts_backup_is_named(self):
        with open(self.path + ".bak", "wb") as f:
            f.write(save_bytes())
        with open(self.path, "wb") as f:
            f.write(b"")
        line = self.refused(MULTISERVER.Context(self.path))
        self.assertTrue(line.endswith("; the save of the last start is AP_1.apsave.bak"), line)

    def test_at_most_a_few_broken_copies(self):
        with open(self.path, "wb") as f:
            for n in range(serve.BROKEN_KEPT + 2):
                f.seek(0)
                f.write(bytes([n]))
                f.flush()
                serve.keep_broken(self.path, now=1_000_000 + n)
        broken = [name for name in self.files() if ".broken-" in name]
        self.assertEqual(serve.BROKEN_KEPT, len(broken))
        with open(os.path.join(self.dir.name, broken[-1]), "rb") as f:
            self.assertEqual(bytes([serve.BROKEN_KEPT + 1]), f.read())

    def test_a_save_is_written_whole_or_not_at_all(self):
        with open(self.path, "wb") as f:
            f.write(save_bytes())
        ctx = MULTISERVER.Context(self.path)
        ctx.init_save(True)
        self.assertTrue(ctx._save())
        self.assertEqual(self.path, ctx.save_filename)
        self.assertNotIn("AP_1.apsave.tmp", self.files())
        with open(self.path, "rb") as f:
            saved = pickle.loads(zlib.decompress(f.read()))
        self.assertIsNone(saved["game_options"]["password"])
        before = open(self.path, "rb").read()
        ctx.fail_save = True
        self.assertFalse(ctx._save())
        self.assertEqual(before, open(self.path, "rb").read())
        self.assertNotIn("AP_1.apsave.tmp", self.files())


class SwitchesTest(unittest.TestCase):
    """The hint switches are read again at main()'s start: a fork of zygote.py gets its environment after the import."""

    def test_the_switches_follow_the_environment(self):
        before = {name: os.environ.get(name) for name in ("AP_POINT_HINTS", "AP_AUTO_HINTS")}
        kept = serve.POINT_HINTS, serve.AUTO_HINTS
        try:
            os.environ["AP_POINT_HINTS"] = "false"
            os.environ.pop("AP_AUTO_HINTS", None)
            serve.read_switches()
            self.assertEqual((False, True), (serve.POINT_HINTS, serve.AUTO_HINTS))
            os.environ["AP_POINT_HINTS"] = "true"
            os.environ["AP_AUTO_HINTS"] = "off"
            serve.read_switches()
            self.assertEqual((True, False), (serve.POINT_HINTS, serve.AUTO_HINTS))
        finally:
            for name, value in before.items():
                if value is None:
                    os.environ.pop(name, None)
                else:
                    os.environ[name] = value
            serve.POINT_HINTS, serve.AUTO_HINTS = kept


class PasswordTest(unittest.TestCase):
    """A4: the room password never reaches a log; A20: the first line isn't waited for for ever."""

    def test_the_filter_masks_messages_and_tracebacks(self):
        stream = io.StringIO()
        handler = logging.StreamHandler(stream)
        handler.addFilter(serve.WithoutSecret("room-secret"))
        logger = logging.getLogger("serve-test")
        logger.addHandler(handler)
        logger.propagate = False
        try:
            logger.warning("Hosting game at %s:%d (%s)", "0.0.0.0", 38281, "Password: room-secret")
            try:
                raise ValueError("refused {'password': 'room-secret'}")
            except ValueError:
                logger.exception("A client connection was refused")
        finally:
            logger.removeHandler(handler)
        self.assertNotIn("room-secret", stream.getvalue())
        self.assertIn("Password: ***", stream.getvalue())
        self.assertIn("'password': '***'", stream.getvalue())

    def test_multiservers_logging_is_masked(self):
        root = logging.getLogger()
        before = root.handlers[:], root.filters[:], root.level
        try:
            serve.mask_logs("room-secret")
            MULTISERVER.Utils.init_logging(name="Server")
            logging.info("Hosting game at %s (%s)", "0.0.0.0:38281", "Password: room-secret")
            written = MULTISERVER.Utils.handlers[-1].stream.getvalue()
        finally:
            root.handlers[:], root.filters[:] = before[0], before[1]
            root.setLevel(before[2])
        self.assertIn("Password: ***", written)
        self.assertNotIn("room-secret", written)

    def test_the_first_line_is_the_password(self):
        self.assertEqual("pw", serve.room_password(io.StringIO("pw\n/players\n")))
        with self.assertRaises(SystemExit):
            serve.room_password(io.StringIO("\n"))

    @unittest.skipIf(os.name == "nt", "select() waits on pipes only on POSIX")
    def test_a_silent_gateway_isnt_waited_for_for_ever(self):
        read, write = os.pipe()
        try:
            with os.fdopen(read) as stream, self.assertRaises(SystemExit) as ended:
                serve.room_password(stream, seconds=0.2)
            self.assertIn("within 0.2 s", str(ended.exception.code))
        finally:
            os.close(write)


def connection(path=None, request_path=None):
    """A client's connection as websockets has it: the legacy server protocol's `path`, the newer API's `request.path`
    (neither: one whose path can't be read)."""
    socket = types.SimpleNamespace()
    if path is not None:
        socket.path = path
    if request_path is not None:
        socket.request = types.SimpleNamespace(path=request_path)
    return socket


class Unreadable:
    """A connection whose path raises as it is read."""

    @property
    def path(self):
        raise RuntimeError("closed")


def client(socket, slot=1):
    return types.SimpleNamespace(socket=socket, team=0, slot=slot, tags=["Tracker", "NoText"], auth=False)


# What everyone is told of a client that isn't Randogeddon's own, in order: as before
ANNOUNCED = ["Join", "TagsChanged", "Chat", "Part"]


class SendLocationsTest(unittest.TestCase):
    """The console's /send_locations: several of a slot's locations checked in one go, by their IDs."""

    def setUp(self):
        MULTISERVER.registered.clear()

    def run_command(self, *words) -> tuple:
        """The command with [words] on a console whose players are Locks (slot 1) and Bob (slot 2): what it returned
        and printed."""
        printed = []
        processor = types.SimpleNamespace(
            ctx=types.SimpleNamespace(player_name_lookup={"Locks": (0, 1), "Bob": (0, 2)}), output=printed.append)
        command = MULTISERVER.ServerCommandProcessor.commands["send_locations"]
        return command(processor, *words), printed

    def test_every_location_goes_in_one_call(self):
        self.assertEqual((True, []), self.run_command("Bob", "7001", "7002", "7003"))
        self.assertEqual([(0, 2, [7001, 7002, 7003])], MULTISERVER.registered)

    def test_an_unknown_player_no_ids_or_a_word_that_isnt_an_id_check_nothing(self):
        for words in (("Nobody", "7001"), ("Bob",), ("Bob", "7001", "Chest"), ()):
            with self.subTest(words=words):
                done, printed = self.run_command(*words)
                self.assertFalse(done)
                self.assertEqual(1, len(printed))
        self.assertEqual([], MULTISERVER.registered)


class OwnConnectionTest(unittest.TestCase):
    """Randogeddon's own connections (on serve.OWN_PATH) join, change their tags and leave without a word to the
    clients; everything else is as before, also for them."""

    def lifetime(self, socket) -> tuple:
        """
        A client on [socket] connects, changes its tags, says something and leaves: the types of what everyone was
        told, and its slot's status and connection time after it joined and after it left.
        """
        ctx = MULTISERVER.Context("unused")
        one = client(socket)

        async def run():
            await MULTISERVER.process_client_cmd(ctx, one, {"cmd": "Connect"})
            joined = (ctx.client_game_state[0, 1], ctx.client_connection_timers[0, 1])
            await MULTISERVER.process_client_cmd(ctx, one, {"cmd": "ConnectUpdate", "tags": ["PopTracker", "Tracker"]})
            await MULTISERVER.process_client_cmd(ctx, one, {"cmd": "Say", "text": "hello"})
            await MULTISERVER.on_client_disconnected(ctx, one)
            return joined, (ctx.client_game_state[0, 1], ctx.client_connection_timers[0, 1])

        joined, left = asyncio.run(run())
        self.assertIsNone(serve.quiet_client.get())
        return [notice["type"] for notice in ctx.told], joined, left

    def test_an_own_connection_joins_and_leaves_without_a_word(self):
        told, joined, left = self.lifetime(connection(path=serve.OWN_PATH))
        # What it says itself still goes out
        self.assertEqual(["Chat"], told)
        self.assertEqual(("connected", "joined"), joined)
        self.assertEqual(("unknown", "left"), left)

    def test_the_newer_api_a_query_and_a_trailing_slash_are_read_too(self):
        for socket in (connection(request_path=serve.OWN_PATH), connection(path=serve.OWN_PATH + "/"),
                       connection(path=serve.OWN_PATH + "?from=tracker"),
                       connection(request_path=serve.OWN_PATH + "/?from=tracker")):
            with self.subTest(socket=socket):
                self.assertEqual(["Chat"], self.lifetime(socket)[0])

    def test_every_other_connection_is_announced_as_before(self):
        for socket in (connection(path="/"), connection(path=""), connection(path=serve.OWN_PATH + "-tracker"),
                       connection(path=serve.OWN_PATH + "/more"), connection(path=serve.OWN_PATH.upper()),
                       connection(path="/x" + serve.OWN_PATH), connection(path=serve.OWN_PATH.encode()),
                       connection(request_path="/"), connection(), Unreadable()):
            with self.subTest(socket=socket):
                told, joined, left = self.lifetime(socket)
                self.assertEqual(ANNOUNCED, told)
                self.assertEqual(("connected", "joined"), joined)
                self.assertEqual(("unknown", "left"), left)

    def test_another_clients_notices_go_out_meanwhile(self):
        ctx = MULTISERVER.Context("unused")
        own = client(connection(path=serve.OWN_PATH))
        # A player on the same slot, joining while the own connection's joining waits
        player = client(connection(path="/"))
        go = None

        async def slow_join(ctx, joining):
            await go.wait()
            ctx.broadcast_text_all("own", {"type": "Join", "team": joining.team, "slot": joining.slot})

        async def run():
            nonlocal go
            go = asyncio.Event()
            waiting = asyncio.create_task(serve.quietly(slow_join)(ctx, own))
            await asyncio.sleep(0)
            await MULTISERVER.process_client_cmd(ctx, player, {"cmd": "Connect"})
            go.set()
            await waiting

        asyncio.run(run())
        self.assertEqual(["Join"], [notice["type"] for notice in ctx.told])
        self.assertIn("has joined", ctx.told[0]["text"])

    def test_only_the_own_clients_joining_leaving_and_tags_are_left_out(self):
        ctx = MULTISERVER.Context("unused")
        own = client(connection(path=serve.OWN_PATH))
        token = serve.quiet_client.set(own)
        try:
            ctx.broadcast_text_all("another slot", {"type": "Join", "team": 0, "slot": 2})
            ctx.broadcast_text_all("another team", {"type": "Part", "team": 1, "slot": 1})
            ctx.broadcast_text_all("a goal", {"type": "Goal", "team": 0, "slot": 1})
            ctx.broadcast_text_all("no arguments")
            ctx.broadcast_text_all("left out", {"type": "TagsChanged", "team": 0, "slot": 1})
        finally:
            serve.quiet_client.reset(token)
        self.assertEqual(["another slot", "another team", "a goal", "no arguments"], [n["text"] for n in ctx.told])


# Run in a process of its own (this module's stand-in is MultiServer here) with Archipelago's own MultiServer and
# serve.py's patches: argv Archipelago's directory, serve.py's, and the paths to try ("-": none readable). Prints one
# JSON line per path: what a player's text client was told (the PrintJSON types), and whether the slot's status and
# connection time were set when the client joined and when it left. Its one slot and game are made up (as in
# send_location_probe.py); the client connects as a tracker without text, as Randogeddon's do.
REAL_MULTISERVER = r'''
import asyncio, json, os, sys
ap_home, here = sys.argv[1], sys.argv[2]
os.chdir(ap_home)
sys.path[:0] = [ap_home, here]
import MultiServer
from NetUtils import ClientStatus, NetworkSlot, SlotType
from Utils import Version, version_tuple
import serve
serve.install()

GAME = "Probe Game"


def multidata():
    return {
        "version": tuple(version_tuple),
        "minimum_versions": {"server": (0, 1, 6), "clients": {}},
        "slot_info": {1: NetworkSlot("Alpha", GAME, SlotType.player)},
        "seed_name": "probe",
        "connect_names": {"Alpha": (0, 1)},
        "locations": {1: {}},
        "slot_data": {1: {}},
        "er_hint_data": {},
        "precollected_items": {1: []},
        "precollected_hints": {1: []},
        "datapackage": {GAME: {"item_name_to_id": {}, "item_name_groups": {}, "checksum": "probe",
                               "location_name_to_id": {}, "location_name_groups": {}}},
    }


class Socket:
    """A connection as websockets.serve's legacy protocol has it: its request's path (None: none); closed, so nothing
    is sent to it."""

    def __init__(self, path=None):
        if path is not None:
            self.path = path
        self.extensions = []
        self.open = False


async def run(path):
    ctx = MultiServer.Context("localhost", 0, "", "", 1, 10, False)
    ctx._load(multidata(), False)
    # A player's text client, in already: what everyone is told, it is sent (in a task of its own)
    watcher = MultiServer.Client(Socket("/"), ctx)
    watcher.auth, watcher.team, watcher.slot, watcher.tags = True, 0, 1, ["TextOnly"]
    ctx.endpoints.append(watcher)
    told = []

    async def send(endpoints, message):
        if watcher in list(endpoints):
            told.append(message)

    ctx.broadcast_send_encoded_msgs = send
    client = MultiServer.Client(Socket(path), ctx)
    ctx.endpoints.append(client)
    await MultiServer.process_client_cmd(ctx, client, {
        "cmd": "Connect", "password": "", "game": "", "name": "Alpha", "uuid": "probe", "version": Version(0, 6, 8),
        "items_handling": 0, "tags": ["Tracker", "NoText"], "slot_data": False})
    joined = [ctx.client_game_state[0, 1] == ClientStatus.CLIENT_CONNECTED, (0, 1) in ctx.client_connection_timers]
    await MultiServer.process_client_cmd(ctx, client, {"cmd": "ConnectUpdate",
                                                       "tags": ["PopTracker", "Tracker", "NoText"]})
    ctx.client_connection_timers.pop((0, 1), None)
    await ctx.disconnect(client)
    left = [ctx.client_game_state[0, 1] == ClientStatus.CLIENT_UNKNOWN, (0, 1) in ctx.client_connection_timers]
    await asyncio.sleep(0.5)
    return {"path": path, "told": [packet.get("type") for text in told for packet in json.loads(text)],
            "joined": joined, "left": left}


for path in sys.argv[3:]:
    print(json.dumps(asyncio.run(run(None if path == "-" else path))))
'''

AP_HOME = os.environ.get("AP_HOME", "")


@unittest.skipUnless(os.path.isfile(os.path.join(AP_HOME, "MultiServer.py")),
                     "AP_HOME is not set to an Archipelago release's directory")
class OwnConnectionArchipelagoTest(unittest.TestCase):
    """The same with Archipelago's own MultiServer: what serve.py's patches depend on is there as they expect it."""

    def test_own_connections_are_quiet_with_archipelagos_multiserver(self):
        own = [serve.OWN_PATH, serve.OWN_PATH + "/?from=tracker"]
        others = ["/", serve.OWN_PATH + "-tracker", "-"]
        done = subprocess.run([sys.executable, "-c", REAL_MULTISERVER, AP_HOME, HERE] + own + others,
                              capture_output=True, text=True, timeout=300,
                              env={**os.environ, "AP_HOME": AP_HOME, "SKIP_REQUIREMENTS_UPDATE": "true"})
        self.assertEqual(0, done.returncode, done.stdout[-2000:] + "\n" + done.stderr[-3000:])
        results = {}
        for line in done.stdout.splitlines():
            if line.startswith('{"path"'):
                result = json.loads(line)
                results["-" if result["path"] is None else result["path"]] = result
        self.assertEqual(own + others, list(results), done.stdout[-2000:])
        for path, result in results.items():
            with self.subTest(path=path):
                self.assertEqual([] if path in own else ["Join", "TagsChanged", "Part"], result["told"])
                self.assertEqual([True, True], result["joined"])
                self.assertEqual([True, True], result["left"])


if __name__ == "__main__":
    unittest.main()
