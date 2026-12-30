"""Build one local FCSE plugin from the v0.32 source template."""

import argparse
import hashlib
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "src" / "ragdoll_retention.lua.in"
OUTPUT = ROOT / "build" / "ragdoll_retention.lua"
ENGINE_SHA256 = "6353936a54aa841350bb30ff005727859cdef1aa10c209209b220b399e862765"
MARKER = re.compile(r"\{\{sig:(0x[0-9a-fA-F]+):(\d+):([xX])\}\}")


def render(source: str, engine: bytes) -> bytes:
    """Resolve compatibility checks against one exact, read-only game image."""
    if hashlib.sha256(engine).hexdigest() != ENGINE_SHA256:
        raise ValueError("Unsupported Dunia.dll SHA-256. No output written.")

    def resolve(match: re.Match) -> str:
        rva, length, case = match.groups()
        # The verified image maps the code section at RVA 0x1000, file 0x400.
        address, size = int(rva, 16), int(length)
        offset = address - 0x1000 + 0x400
        if address < 0x1000 or not 1 <= size <= 64 or offset + size > len(engine):
            raise ValueError("Invalid compatibility marker at " + rva)
        value = engine[offset:offset + size].hex()
        return value.upper() if case == "X" else value

    text, count = MARKER.subn(resolve, source)
    if count != 26 or "{{sig:" in text:
        raise ValueError("Expected 20 hook markers and 6 auxiliary checks.")
    # Preserve the exact v0.32 file hash used by existing upgrade scripts.
    text = text.rstrip("\n") + "\n" * 14
    return text.replace("\n", "\r\n").encode("utf-8")


def build(engine_path: Path) -> Path:
    data = render(SOURCE.read_text(encoding="utf-8"), engine_path.read_bytes())
    OUTPUT.parent.mkdir(exist_ok=True)
    OUTPUT.write_bytes(data)
    print(f"Built {OUTPUT.name}  SHA-256 {hashlib.sha256(data).hexdigest()}")
    return OUTPUT


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path, help="Local, supported Dunia.dll")
    try:
        build(parser.parse_args().engine)
    except (OSError, ValueError) as error:
        parser.error(str(error))
