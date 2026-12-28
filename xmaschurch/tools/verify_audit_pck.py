#!/usr/bin/env python3
"""Verify Xmaschurch's Windows export-pack (Godot 4.8 standalone PCK v4)."""
import argparse
import hashlib
from pathlib import Path
import re
import struct
import sys

HEADER = struct.Struct("<4s5I2Q")
ENTRY = struct.Struct("<QQ16sI")
PATH = re.compile(rb'^path(?:\.[\w-]+)?="res://([^"\r\n]+)"', re.M)
ACTIVE_CONFESSIONS = ("day1_01_oldwoman", "day1_02_man", "day1_03_boy", "day1_06_silent")
ARCHIVED = ("night0_test", "day1_04_woman", "day1_05_knows")
REQUIRED = (
    "project.binary", "main.tscn",
    "scenes/environment/static_world/chapel_dressing_baked.tscn",
    "scenes/environment/static_world/winter_yard_baked.tscn",
    "scenes/dreams/dream_0/forest_ground_mesh.res",
    "scenes/dreams/dream_0/forest_ground_collision.res",
    "scenes/dreams/red_room_authored.tscn",
    "scenes/church/roof_route.tscn",
    "scenes/events/day_02/sauna_open_window.tscn",
    "scenes/yard/sauna.tscn",
) + tuple(
    "scenes/church/roof_timber_baked/roof_" + name + ".res"
    for name in ("ladder", "gate_bar", "beam_a", "beam_b", "cross_footing", "supports")
) + tuple(
    "scenes/yard/sauna_window_baked/sauna_window_" + name + ".res"
    for name in ("rear_wall", "rear_collision", "tile0")
) + tuple(
    directory + name + extension
    for name in ACTIVE_CONFESSIONS
    for directory, extension in (("data/confessions/", ".tres"), ("data/dialogues/", ".dialogue"))
)
FORBIDDEN = (
    "scenes/events/day_03/night3_finale.tscn",
    "scenes/events/day_03/night3_finale.gd",
) + tuple(
    directory + name + extension
    for name in ARCHIVED
    for directory, extension in (("data/confessions/", ".tres"), ("data/dialogues/", ".dialogue"))
)


def read_exact(file, length):
    data = file.read(length)
    if len(data) != length:
        raise ValueError(f"Truncated PCK at byte {file.tell()}")
    return data


def verify(path):
    problems = []
    with path.open("rb") as file:
        total = path.stat().st_size
        magic, version, major, minor, _patch, flags, base, index = HEADER.unpack(read_exact(file, HEADER.size))
        if (magic, version, major, minor, flags) != (b"GDPC", 4, 4, 8, 2):
            raise ValueError("Expected unencrypted standalone Godot 4.8 PCK v4 with relative file offsets")
        if not HEADER.size <= base < index < total:
            raise ValueError("Invalid directory or base offset")
        file.seek(index)
        count = struct.unpack("<I", read_exact(file, 4))[0]
        if count > (total - index) // (4 + ENTRY.size):
            raise ValueError("Invalid entry count")
        entries = {}
        for _ in range(count):
            length = struct.unpack("<I", read_exact(file, 4))[0]
            if not 0 < length < 65536:
                raise ValueError("Invalid entry path length")
            name = read_exact(file, length).rstrip(b"\0").decode().removeprefix("res://")
            off, size, expected, entry_flags = ENTRY.unpack(read_exact(file, ENTRY.size))
            if name in entries or base + off + size > index or entry_flags != 0:
                raise ValueError(f"Unexpected duplicate, encrypted, or out-of-range entry: {name}")
            entries[name] = (base + off, size, expected)
        if file.tell() != total:
            raise ValueError("Unexpected trailing PCK directory data")

        def read_entry(name):
            off, size, expected = entries[name]
            file.seek(off)
            data = read_exact(file, size)
            if hashlib.md5(data, usedforsecurity=False).digest() != expected:
                problems.append(f"Archive entry checksum mismatch: {name}")
            return data

        def candidates(resource):
            return [name for name in (resource, resource + ".remap", resource + ".import") if name in entries]

        remaps = {}
        for name in entries:
            if name.endswith((".import", ".remap")):
                targets = [x.decode() for x in PATH.findall(read_entry(name))]
                remaps[name] = targets
                if targets and not any(target in entries for target in targets):
                    problems.append(f"Remap has no packaged target: {name}: {targets}")

        for resource in REQUIRED:
            paths = candidates(resource)
            if not paths:
                problems.append(f"Required resource missing: {resource}")
            for name in paths:
                if name in remaps:
                    targets = [target for target in remaps[name] if target in entries]
                    if not targets:
                        problems.append(f"Required resource has no packaged payload: {name}")
                    for target in targets:
                        read_entry(target)
                else:
                    read_entry(name)

        forbidden_ids = {
            hashlib.md5(("res://" + name).encode(), usedforsecurity=False).hexdigest()
            for name in FORBIDDEN
        }
        forbidden_bytecode = {name + "c" for name in FORBIDDEN if name.endswith(".gd")}
        for resource in FORBIDDEN:
            if candidates(resource):
                problems.append(f"Unexpected archived resource: {resource}")
        # Godot names converted payloads using the source path's MD5.
        # Do not accidentally reject a live character profile merely because
        # its basename matches a retired confession event/dialogue.
        for name in entries:
            if (
                name.startswith(("docs/", "tools/"))
                or name in forbidden_bytecode
                or (name.startswith(".godot/") and any(token in name for token in forbidden_ids))
            ):
                problems.append(f"Authoring-only payload: {name}")

    for problem in problems:
        print(f"ERROR: {problem}", file=sys.stderr)
    print(
        f"PCK_CHECK entries={count} remaps={len(remaps)} "
        f"required={len(REQUIRED)} forbidden={len(FORBIDDEN)} bytes={total} failures={len(problems)}"
    )
    return int(bool(problems))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    try:
        sys.exit(verify(parser.parse_args().archive))
    except (OSError, UnicodeError, ValueError) as error:
        print(f"PCK_CHECK failed: {error}", file=sys.stderr)
        sys.exit(2)
