#!/usr/bin/env bash
# Builds Windows, Linux and macOS from one Linux machine (GitHub Actions: .github/workflows/build.yml).
# Needs: $GODOT = the Godot 4.7.2 Linux editor binary, export templates installed, python3.
# Makes:  build/Skyfare-<ver>-windows.exe, build/Skyfare-<ver>-linux-x86_64.tar.gz, build/Skyfare-<ver>-macos.zip
set -euo pipefail
cd "$(dirname "$0")/.."
VER=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
echo "Skyfare $VER"

# export/ is git-ignored, so a fresh checkout lacks its .gdignore (without it Godot imports the trial
# takes in export/ and packs them into the game).
mkdir -p export/linux export/mac build
touch export/.gdignore

# The universal Mac build (Apple Silicon too) needs the ETC2/ASTC texture copies: switched on here only,
# so local imports on the Windows machine stay as they are.
if ! grep -q "import_etc2_astc" project.godot; then
	if grep -q "^\[rendering\]" project.godot; then
		sed -i 's/^\[rendering\]$/[rendering]\n\ntextures\/vram_compression\/import_etc2_astc=true/' project.godot
	else
		printf '\n[rendering]\n\ntextures/vram_compression/import_etc2_astc=true\n' >> project.godot
	fi
fi

"$GODOT" --headless --path . --import || true    # (the exit code of --import is not reliable)

# The taxi's ready-cut doors must fit the model as imported here, or every loading cuts them again (~30 s): door_bake.gd.
timeout 300 "$GODOT" --headless --path . --quit-after 5 -- --new-game > doors.log 2>&1 || true
if grep -q "\[doors\]" doors.log; then
	echo "::warning::the ready-cut taxi doors don't match here: slow loading (door_bake.gd)"
else
	echo "taxi doors: ready-cut file fits"
fi

exp() {   # exp <preset> <path>
	"$GODOT" --headless --path . --export-release "$1" "$2"
	[ -s "$2" ] || { echo "::error::export '$1' made no $2"; exit 1; }
}
exp "Windows Desktop" "export/Skyfare.exe"
exp "Linux" "export/linux/Skyfare.x86_64"
exp "macOS" "export/mac/Skyfare.zip"

cp export/Skyfare.exe "build/Skyfare-$VER-windows.exe"
python3 tools/pack_linux.py
cp "export/Skyfare-$VER-linux-x86_64.tar.gz" build/
cp export/mac/Skyfare.zip "build/Skyfare-$VER-macos.zip"
ls -la build
