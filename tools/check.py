"""Rebuild the plugin and run the offline mock callbacks under Lua 5.3."""

import argparse
import ctypes
import os
from pathlib import Path
import subprocess

from build import ROOT, build


def run_library(path: Path, engine: Path) -> None:
    """Use a trusted, matching-bitness Lua 5.3 shared library without a CLI."""
    lib = ctypes.CDLL(str(path.resolve(strict=True)))
    ptr, string, integer = ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int

    def bind(name, result, *args):
        function = getattr(lib, name)
        function.argtypes, function.restype = args, result
        return function

    new = bind("luaL_newstate", ptr)
    openlibs = bind("luaL_openlibs", None, ptr)
    close = bind("lua_close", None, ptr)
    load = bind("luaL_loadstring", integer, ptr, string)
    call = bind("lua_pcallk", integer, ptr, integer, integer, integer, ctypes.c_ssize_t, ptr)
    message = bind("lua_tolstring", string, ptr, integer, ptr)
    push = bind("lua_pushstring", string, ptr, string)
    setglobal = bind("lua_setglobal", None, ptr, string)
    state = new()
    if not state:
        raise RuntimeError("Could not create Lua state.")
    try:
        openlibs(state)
        push(state, os.fsencode(engine))
        setglobal(state, b"engine_path")
        script = b'arg={engine_path}; dofile("tests/regression.lua")'
        if load(state, script) or call(state, 0, 0, 0, 0, None):
            error = message(state, -1, None) or b"Lua test failed"
            raise RuntimeError(error.decode("utf-8", "replace")[-1000:])
    finally:
        close(state)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path, help="Local, supported Dunia.dll")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--lua", default="lua", help="Lua 5.3 executable on PATH or absolute path")
    group.add_argument("--library", type=Path, help="Trusted Lua 5.3 shared library")
    options = parser.parse_args()
    try:
        engine = options.engine.resolve(strict=True)
        library = options.library.resolve(strict=True) if options.library else None
        build(engine)
        os.chdir(ROOT)
        if library:
            run_library(library, engine)
        else:
            subprocess.run([options.lua, "tests/regression.lua", str(engine)], check=True)
    except (AttributeError, OSError, RuntimeError, ValueError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
