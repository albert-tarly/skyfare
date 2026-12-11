"""Pack the Linux export into one archive a Linux player can unpack and run.

Run after:  & $g --headless --path . --export-release "Linux" export/linux/Skyfare.x86_64
Makes:      export/Skyfare-<version>-linux-x86_64.tar.gz
            (folder Skyfare/: Skyfare.x86_64 with the game data embedded, Skyfare.sh, README-LINUX.txt)

Windows has no Unix file permissions, so the archive sets the "executable" bit itself
(a plain zip made on Windows would make players run chmod +x first).
"""
import io
import re
import sys
import tarfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "export" / "linux"
BIN = "Skyfare.x86_64"

LAUNCHER = """#!/bin/sh
# Starts Skyfare from wherever this folder was unpacked.
cd "$(dirname "$0")" || exit 1
exec ./Skyfare.x86_64 "$@"
"""

README = """Skyfare: Neon Dispatch {ver} - Linux (x86_64)

Run:   ./Skyfare.sh      (or double-click Skyfare.x86_64 in your file manager)

Works on any 64-bit Linux desktop from roughly 2019 on (Ubuntu 20.04+, Fedora, Arch,
Mint, Debian 11+, SteamOS...). Needs a graphics driver with Vulkan; without Vulkan the game
switches to OpenGL by itself. If it won't start, run it from a terminal and send the output.

If you see a "Vulkan" error on an older machine:  ./Skyfare.sh --rendering-driver opengl3
Saves and settings: ~/.local/share/Godot/app_userdata/Skyfare/
"""


def version() -> str:
    m = re.search(r'config/version="([^"]+)"', (ROOT / "project.godot").read_text(encoding="utf-8"))
    return m.group(1) if m else "dev"


def add_bytes(tar: tarfile.TarFile, name: str, data: bytes, mode: int) -> None:
    info = tarfile.TarInfo(name)
    info.size = len(data)
    info.mode = mode
    info.mtime = int(time.time())
    tar.addfile(info, io.BytesIO(data))


def main() -> int:
    binary = SRC / BIN
    if not binary.exists():
        print(f"missing {binary}: export the Linux preset first", file=sys.stderr)
        return 1
    ver = version()
    out = ROOT / "export" / f"Skyfare-{ver}-linux-x86_64.tar.gz"
    with tarfile.open(out, "w:gz") as tar:
        info = tar.gettarinfo(str(binary), f"Skyfare/{BIN}")
        info.mode = 0o755
        info.uid = info.gid = 0
        info.uname = info.gname = ""
        with open(binary, "rb") as f:
            tar.addfile(info, f)
        add_bytes(tar, "Skyfare/Skyfare.sh", LAUNCHER.encode(), 0o755)
        add_bytes(tar, "Skyfare/README-LINUX.txt", README.format(ver=ver).encode(), 0o644)
    print(f"{out}  {out.stat().st_size / 1e6:.0f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
