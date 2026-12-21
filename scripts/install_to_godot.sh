#!/usr/bin/env bash
# Build the HopsicleAdMob addon and install it into a Godot project.
#
#   scripts/install_to_godot.sh [GODOT_PROJECT_DIR] [configure options]
#
# GODOT_PROJECT_DIR defaults to $GODOT_PROJECT, then to ../bouncyblast.
# Configure options (all optional) are written to project.godot:
#   --app-id ca-app-pub-XXX~YYY
#   --interstitial ca-app-pub-XXX/ZZZ
#   --rewarded ca-app-pub-XXX/ZZZ
#   --live-ads            turn off Google's test ad units (store builds only)
#   --test-ads            turn them back on
# Set SKIP_BUILD=1 to reuse the last build in dist/.
#
# Close the project in the Godot editor first: an open editor can overwrite
# project.godot with its in-memory copy.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADDON_NAME="HopsicleAdMob"

PROJECT="${GODOT_PROJECT:-$ROOT/../bouncyblast}"
if [[ $# -gt 0 && "$1" != --* ]]; then
	PROJECT="$1"
	shift
fi
PROJECT="$(cd "$PROJECT" 2>/dev/null && pwd)" || { echo "error: Godot project directory not found" >&2; exit 1; }
[[ -f "$PROJECT/project.godot" ]] || { echo "error: $PROJECT has no project.godot" >&2; exit 1; }

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
	echo "==> Building $ADDON_NAME"
	(cd "$ROOT" && ./gradlew assemble -q)
fi

SRC="$ROOT/dist/addons/$ADDON_NAME"
PLUGINS="$ROOT/dist/android/plugins"
[[ -f "$PLUGINS/$ADDON_NAME.aar" && -f "$PLUGINS/$ADDON_NAME.gdap" ]] || { echo "error: no build in $SRC (run without SKIP_BUILD)" >&2; exit 1; }

echo "==> Copying addon to $PROJECT/addons/$ADDON_NAME"
mkdir -p "$PROJECT/addons"
# --delete only inside the addon folder; *.import/*.uid are Godot's own files.
rsync -a --delete --exclude '*.import' --exclude '*.uid' "$SRC/" "$PROJECT/addons/$ADDON_NAME/"

echo "==> Copying $ADDON_NAME.aar and .gdap to $PROJECT/android/plugins"
mkdir -p "$PROJECT/android/plugins"
cp "$PLUGINS/$ADDON_NAME.aar" "$PLUGINS/$ADDON_NAME.gdap" "$PROJECT/android/plugins/"

if [[ -f "$ROOT/google-services.json" ]]; then
	echo "==> Copying google-services.json to $PROJECT/android"
	mkdir -p "$PROJECT/android"
	cp "$ROOT/google-services.json" "$PROJECT/android/google-services.json"
fi

echo "==> Configuring project"
python3 "$ROOT/scripts/configure_godot_project.py" "$PROJECT" "$@"
echo "==> Done"
