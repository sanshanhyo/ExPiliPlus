"""Check the Lua FFI library in each release split or the Windows app directory."""

import argparse
import ctypes
from pathlib import Path
import struct
import sys
import zipfile

from android_media_kit_native import ABIS, elf_exports


EXPORTS = {
    "yuri_lua_abi", "yuri_lua_run", "yuri_lua_alloc", "yuri_lua_free",
    "yuri_lua_session_create", "yuri_lua_session_run", "yuri_lua_session_destroy",
}


def verify_license(data):
    if b"PUC-Rio" not in data or b"Permission is hereby granted" not in data:
        raise ValueError("missing embedded Lua license")


def verify_apk(path):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        abis = {n.split("/")[1] for n in names if n.startswith("lib/") and n.endswith("/libapp.so")}
        if not abis or not abis.issubset(ABIS):
            raise ValueError(f"unexpected Flutter ABIs in {path}: {abis}")
        for abi in sorted(abis):
            name = f"lib/{abi}/libyuri_lua.so"
            if names.count(name) != 1:
                raise ValueError(f"expected exactly one {name} in {path}")
            data = archive.read(name)
            elf_exports(data, abi, EXPORTS)
            verify_license(data)
            print(f"{path.name} {abi}: Lua {len(data)} bytes, {archive.getinfo(name).compress_size} packed")


def verify_windows(bundle):
    path = (bundle / "yuri_lua.dll").resolve(strict=True)
    verify_license(path.read_bytes())
    # Load the same concrete file as the desktop host, not another DLL on PATH.
    lua = ctypes.CDLL(str(path))
    for name in EXPORTS:
        getattr(lua, name)
    lua.yuri_lua_abi.restype = ctypes.c_uint32
    if lua.yuri_lua_abi() != 1:
        raise ValueError("unsupported Lua bridge ABI")
    # Exercise the one-shot and resident FFI symbols with one empty metadata table. This also
    # catches missing runtime dependencies and calling convention mismatches.
    u32 = ctypes.c_uint32
    ptr = ctypes.c_void_p
    lua.yuri_lua_alloc.argtypes = [u32]
    lua.yuri_lua_alloc.restype = ptr
    lua.yuri_lua_free.argtypes = [ptr]
    lua.yuri_lua_free.restype = None
    lua.yuri_lua_run.argtypes = [ptr, u32, ptr, u32, u32]
    lua.yuri_lua_run.restype = ctypes.c_int32
    lua.yuri_lua_session_create.argtypes = [u32]
    lua.yuri_lua_session_create.restype = ptr
    lua.yuri_lua_session_run.argtypes = [ptr, ptr, u32, ptr, u32]
    lua.yuri_lua_session_run.restype = ctypes.c_int32
    lua.yuri_lua_session_destroy.argtypes = [ptr]
    lua.yuri_lua_session_destroy.restype = None
    source = b"return {}"
    request = struct.pack("<I", len(source)) + source + struct.pack("<I", 0)
    capacity = 256 * 1024
    arg = lua.yuri_lua_alloc(len(request))
    result = lua.yuri_lua_alloc(capacity)
    try:
        if not arg or not result:
            raise ValueError("Lua buffer allocation failed")
        ctypes.memmove(arg, request, len(request))
        size = lua.yuri_lua_run(arg, len(request), result, capacity, 1)
        if size != 5 or ctypes.string_at(result, 5) != struct.pack("<BI", 7, 0):
            raise ValueError("Lua metadata smoke test failed")
    finally:
        lua.yuri_lua_free(result)
        lua.yuri_lua_free(arg)
    session = lua.yuri_lua_session_create(1)
    if not session:
        raise ValueError("Lua session allocation failed")
    try:
        result = ctypes.create_string_buffer(capacity)
        for expected in (1, 2):
            src = b"local n=0; return {test=function() n=n+1; return n end}" if expected == 1 else b""
            frame = struct.pack("<I", len(src)) + src + struct.pack("<I", 4) + b"test" + struct.pack("<BI", 7, 0)
            size = lua.yuri_lua_session_run(session, frame, len(frame), result, capacity)
            if size != 9 or ctypes.string_at(result, size) != struct.pack("<Bq", 3, expected):
                raise ValueError("Lua session smoke test failed")
    finally:
        lua.yuri_lua_session_destroy(session)
    print(f"{path.name}: Lua ABI 1, {path.stat().st_size} bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    targets = parser.add_mutually_exclusive_group(required=True)
    targets.add_argument("--apk", type=Path, action="append")
    targets.add_argument("--windows", type=Path)
    args = parser.parse_args()
    try:
        if args.windows:
            verify_windows(args.windows)
        else:
            for apk in args.apk:
                verify_apk(apk)
    except (OSError, ValueError, AttributeError, zipfile.BadZipFile) as error:
        sys.exit(f"Lua release verification failed: {error}")
