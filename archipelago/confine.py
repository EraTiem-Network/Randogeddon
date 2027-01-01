"""Shuts one of Archipelago's processes in: third-party APWorld code runs in all of them, as one user.

  python -I -S confine.py '<spec>' <command> ...   shuts itself in, then becomes the command
  enter(spec)                                      a zygote's fork (zygote.py), which can't become another program

The spec is a JSON object:
  write    folders it reads and writes (its session's, its temporary one)
  read     more files and folders it reads
  logs     folders it writes files in, sees the names of and clears, but doesn't read (refused inside one it reads:
           Landlock can't take a part of that back)
  network  "none"           no network at all
           "serve:<port>"   takes TCP connections on that port, opens none
           "connect:<port>" opens TCP connections to that port alone, takes none
           "web"            opens TCP connections to WEB_PORTS and asks DNS, takes none
           "forks"          a zygote: whatever one of its forks may have, but no connection out

Without arguments: prints the kernel's Landlock ABI (0: none).

What holds (none of it needs a privilege, all of it stays through fork and exec, and it can only get tighter):
- Files (Landlock): of SYSTEM everything is read, nothing is written; of all else (the data folder with every session,
  the temporary folder, the gateway's own program) only what the spec names is there.
- The other processes (Landlock): their memory, environment and open files are out of reach; from ABI 6 on (Linux 6.12)
  it can't signal them either.
- The network (seccomp, and Landlock's ports from ABI 4, Linux 6.7): only Unix sockets and TCP as the spec says; UDP
  for "web" alone.
Where the kernel has no Landlock only the seccomp part holds (abi() says so; the gateway logs it); any other failure
ends the process.
"""
import ctypes
import errno
import json
import os
import platform
import struct
import sys

# What every process reads: the system, the releases and PopTracker (/opt), the releases' custom_worlds
SYSTEM = ("bin", "dev", "etc", "lib", "lib64", "opt", "proc", "sbin", "sys", "usr", "var/lib/archipelago/worlds")

# HTTPS, DNS, and the port of Final Fantasy Mystic Quest's second map service
WEB_PORTS = (53, 443, 5271)

# Landlock (linux/landlock.h): its system calls, the same on every architecture, and its rights by the ABI they came in
CREATE_RULESET, ADD_RULE, RESTRICT_SELF = 444, 445, 446
RULE_PATH, RULE_PORT = 1, 2
EXECUTE, WRITE_FILE, READ_FILE, READ_DIR = 1, 2, 4, 8
REFER, TRUNCATE = 1 << 13, 1 << 14
ALL_RIGHTS = {1: (1 << 13) - 1, 2: (1 << 14) - 1, 3: (1 << 15) - 1}
READ = EXECUTE | READ_FILE | READ_DIR
OF_A_FILE = EXECUTE | WRITE_FILE | READ_FILE | TRUNCATE
BIND_TCP, CONNECT_TCP = 1, 2
SCOPE_ABSTRACT_SOCKET, SCOPE_SIGNAL = 1, 2

# seccomp: the system calls' numbers by architecture (the kernel's audit number, then the calls)
ARCHITECTURES = {
    "x86_64": (0xC000003E, dict(seccomp=317, socket=41, connect=42, listen=50, sendto=44, sendmsg=46, sendmmsg=307,
                                ptrace=101, process_vm_readv=310, process_vm_writev=311, io_uring_setup=425)),
    "aarch64": (0xC00000B7, dict(seccomp=277, socket=198, connect=203, listen=201, sendto=206, sendmsg=211,
                                 sendmmsg=269, ptrace=117, process_vm_readv=270, process_vm_writev=271,
                                 io_uring_setup=425)),
}
NEVER = ("ptrace", "process_vm_readv", "process_vm_writev", "io_uring_setup")
AF_UNIX, AF_INET, AF_INET6, SOCK_STREAM, SOCK_DGRAM = 1, 2, 10, 1, 2
MSG_FASTOPEN = 0x20000000
LOAD, MASK, EQUAL, AT_LEAST, ANY_BIT, RETURN = 0x20, 0x54, 0x15, 0x35, 0x45, 0x06
ALLOW, DENY = 0x7FFF0000, 0x00050000 | errno.EACCES


def libc() -> ctypes.CDLL:
    library = ctypes.CDLL(None, use_errno=True)
    library.syscall.restype = ctypes.c_long
    return library


def call(number: int, *args) -> int:
    """The system call [number]; raises OSError where it fails."""
    result = libc().syscall(ctypes.c_long(number),
                            *(ctypes.c_long(arg) if isinstance(arg, int) else arg for arg in args))
    if result < 0:
        code = ctypes.get_errno()
        raise OSError(code, os.strerror(code))
    return result


def abi() -> int:
    """The kernel's Landlock ABI; 0: it has none (or it is off)."""
    try:
        return call(CREATE_RULESET, None, 0, 1)
    except OSError:
        return 0


def network_of(spec: dict) -> tuple:
    """The spec's network: its kind and its port (None: no single one)."""
    kind, _, port = spec.get("network", "none").partition(":")
    if kind not in ("none", "serve", "connect", "web", "forks") or (kind in ("serve", "connect")) != port.isdigit():
        raise ValueError(f"no network {spec['network']!r}")
    return kind, int(port) if port else None


def restrict_files(spec: dict, version: int) -> None:
    """Landlock's part: the files, the ports, the other processes."""
    kind, port = network_of(spec)
    rights = ALL_RIGHTS[min(version, 3)]
    attributes = struct.pack("=Q", rights)
    if version >= 4:
        attributes += struct.pack("=Q", CONNECT_TCP if kind == "forks" else BIND_TCP | CONNECT_TCP)
    if version >= 6:
        attributes += struct.pack("=Q", SCOPE_ABSTRACT_SOCKET | SCOPE_SIGNAL)
    ruleset = call(CREATE_RULESET, attributes, len(attributes), 0)
    try:
        reads = ["/" + name for name in SYSTEM] + spec.get("read", [])
        writes = spec.get("write", []) + ["/dev/null"]
        logs = rights & ~READ_FILE
        readable = [os.path.realpath(path) for path in reads + spec.get("write", [])]
        for path in map(os.path.realpath, spec.get("logs", [])):
            if any(os.path.commonpath((path, other)) == other for other in readable):
                raise ValueError(f"{path} would be readable")
        for paths, allowed in ((reads, READ & rights), (writes, rights), (spec.get("logs", []), logs)):
            for path in paths:
                beneath(ruleset, path, allowed)
        if version >= 4:
            for one in WEB_PORTS if kind == "web" else () if port is None else (port,):
                rule = struct.pack("=QQ", BIND_TCP if kind == "serve" else CONNECT_TCP, one)
                call(ADD_RULE, ruleset, RULE_PORT, rule, 0)
        call(RESTRICT_SELF, ruleset, 0)
    finally:
        os.close(ruleset)


def beneath(ruleset: int, path: str, allowed: int) -> None:
    """[path], and everything in it, with the rights [allowed]; nothing where it isn't there (a link to nowhere)."""
    try:
        fd = os.open(path, os.O_PATH | os.O_CLOEXEC)
    except FileNotFoundError:
        return
    try:
        if not os.path.isdir(path):
            allowed &= OF_A_FILE
        call(ADD_RULE, ruleset, RULE_PATH, struct.pack("=Qi", allowed, fd), 0)
    finally:
        os.close(fd)


def program(kind: str, machine: str = None) -> list:
    """The seccomp filter for the network [kind]: its instructions (code, jump if true, jump if false, value)."""
    audit, calls = ARCHITECTURES[machine or platform.machine()]
    # A jump's place is filled in below: True to the end that allows, False to the one that denies, None: the next one
    filter_, low = [(LOAD, None, None, 4), (EQUAL, None, False, audit), (LOAD, None, None, 0)], 16
    if audit == 0xC000003E:
        filter_.append((AT_LEAST, False, None, 0x40000000))  # x32's calls
    denied = list(NEVER) + {"serve": ["connect"], "connect": ["listen"], "web": ["listen"]}.get(kind, [])
    filter_ += [(EQUAL, False, None, calls[name]) for name in denied]
    if kind != "none":
        # A connection made by the first packet (TCP Fast Open) is none that connect() sees
        for name, argument in (("sendto", 3), ("sendmsg", 2), ("sendmmsg", 3)):
            filter_ += [(EQUAL, None, 2, calls[name]), (LOAD, None, None, low + 8 * argument),
                        (ANY_BIT, False, True, MSG_FASTOPEN)]
    filter_ += [(EQUAL, None, True, calls["socket"]), (LOAD, None, None, low), (EQUAL, True, None, AF_UNIX)]
    if kind != "none":
        # TCP alone ("web": UDP too): its type without the flags, its protocol the type's own or TCP by name (not MPTCP)
        filter_ += [(EQUAL, 1, None, AF_INET), (EQUAL, None, False, AF_INET6), (LOAD, None, None, low + 8),
                    (MASK, None, None, 0xF)]
        if kind == "web":
            filter_.append((EQUAL, True, None, SOCK_DGRAM))
        filter_ += [(EQUAL, None, False, SOCK_STREAM), (LOAD, None, None, low + 16), (EQUAL, True, None, 0),
                    (EQUAL, True, None, 6)]
    deny, allow = len(filter_), len(filter_) + 1

    def jump(at: int, to) -> int:
        if to is None:
            return 0
        return (allow if to else deny) - at - 1 if isinstance(to, bool) else to

    done = [(code, jump(at, yes), jump(at, no), value) for at, (code, yes, no, value) in enumerate(filter_)]
    return done + [(RETURN, 0, 0, DENY), (RETURN, 0, 0, ALLOW)]


def restrict_calls(kind: str) -> None:
    """seccomp's part: the sockets, and what reaches into another process."""
    instructions = b"".join(struct.pack("=HBBI", *instruction) for instruction in program(kind))
    buffer = ctypes.create_string_buffer(instructions, len(instructions))
    header = struct.pack("@HP", len(instructions) // 8, ctypes.addressof(buffer))
    call(ARCHITECTURES[platform.machine()][1]["seccomp"], 1, 0, header)


def enter(spec: dict) -> int:
    """Shuts this process in as [spec] says (it must have one thread only): the Landlock ABI that holds, 0 for none."""
    if libc().prctl(38, 1, 0, 0, 0) != 0:  # PR_SET_NO_NEW_PRIVS, which both need
        raise OSError(ctypes.get_errno(), "no_new_privs")
    version = abi()
    if version:
        restrict_files(spec, version)
    restrict_calls(network_of(spec)[0])
    return version


def main() -> None:
    if len(sys.argv) == 1:
        print(abi())
        return
    enter(json.loads(sys.argv[1]))
    os.execvp(sys.argv[2], sys.argv[2:])


if __name__ == "__main__":
    main()
