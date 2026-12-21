#!/usr/bin/env python3
"""Configure a Godot 4 project for the HopsicleAdMob addon. Safe to run repeatedly.

- project.godot: enables the editor plugin, registers the HopsicleAds autoload,
  and writes any AdMob IDs passed on the command line.
- export_presets.cfg: turns on "Use Gradle Build" and the .gdap plugin for every Android preset.

Edits are line-based and touch only the keys above, so the rest of the
files (and their formatting) stay as they are.
"""
import argparse
import re
import sys
from pathlib import Path

ADDON = "HopsicleAdMob"
PLUGIN_CFG = f"res://addons/{ADDON}/plugin.cfg"
AUTOLOAD_NAME = "HopsicleAds"
AUTOLOAD_VALUE = f'"*res://addons/{ADDON}/HopsicleAds.gd"'
SETTINGS_SECTION = "hopsicle_admob"

SECTION_RE = re.compile(r"^\[([^\]]+)\]\s*$")


def section_bounds(lines, name):
    """Return (header_index, end_index) of a section, or None. end is exclusive."""
    start = None
    for i, line in enumerate(lines):
        m = SECTION_RE.match(line)
        if not m:
            continue
        if start is not None:
            return start, i
        if m.group(1) == name:
            start = i
    return (start, len(lines)) if start is not None else None


def key_index(lines, bounds, key):
    prefix = key + "="
    for i in range(bounds[0] + 1, bounds[1]):
        if lines[i].startswith(prefix):
            return i
    return None


def set_key(lines, section, key, value, first=False):
    """Set key=value in section; create the section at the end if missing. Returns True if changed."""
    new_line = f"{key}={value}"
    bounds = section_bounds(lines, section)
    if bounds is None:
        while lines and lines[-1].strip() == "":
            lines.pop()
        lines.extend(["", f"[{section}]", "", new_line])
        return True
    idx = key_index(lines, bounds, key)
    if idx is not None:
        if lines[idx] == new_line:
            return False
        lines[idx] = new_line
        return True
    if first:
        insert_at = bounds[0] + 1
        while insert_at < bounds[1] and lines[insert_at].strip() == "":
            insert_at += 1
    else:
        insert_at = bounds[1]
        while insert_at > bounds[0] + 1 and lines[insert_at - 1].strip() == "":
            insert_at -= 1
    lines.insert(insert_at, new_line)
    return True


def gd_string(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def configure_project_godot(project, args):
    path = project / "project.godot"
    lines = path.read_text(encoding="utf-8").splitlines()
    changed = False

    # Editor plugin
    bounds = section_bounds(lines, "editor_plugins")
    plugins = []
    if bounds:
        idx = key_index(lines, bounds, "enabled")
        if idx is not None:
            plugins = re.findall(r'"([^"]*)"', lines[idx])
    if PLUGIN_CFG not in plugins:
        plugins.append(PLUGIN_CFG)
    value = "PackedStringArray(" + ", ".join(gd_string(p) for p in plugins) + ")"
    changed |= set_key(lines, "editor_plugins", "enabled", value)

    # Autoload, placed first so it is set up before the game's own autoloads.
    changed |= set_key(lines, "autoload", AUTOLOAD_NAME, AUTOLOAD_VALUE, first=True)

    # AdMob settings
    settings = {}
    if args.app_id:
        settings["android/app_id"] = gd_string(args.app_id)
    if args.interstitial:
        settings["android/interstitial_ad_unit_id"] = gd_string(args.interstitial)
    if args.rewarded:
        settings["android/rewarded_ad_unit_id"] = gd_string(args.rewarded)
    if args.test_ads is not None:
        settings["android/use_test_ad_units"] = "true" if args.test_ads else "false"
    for key, value in settings.items():
        changed |= set_key(lines, SETTINGS_SECTION, key, value)

    if changed:
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"   project.godot: {'updated' if changed else 'already configured'}")


def configure_export_presets(project):
    path = project / "export_presets.cfg"
    if not path.exists():
        print("   export_presets.cfg: not found. Add an Android preset in Project > Export, then run this again.")
        return
    lines = path.read_text(encoding="utf-8").splitlines()
    android = []
    for i, line in enumerate(lines):
        m = SECTION_RE.match(line)
        if m and re.fullmatch(r"preset\.\d+", m.group(1)):
            b = section_bounds(lines, m.group(1))
            if any(lines[j].strip() == 'platform="Android"' for j in range(b[0] + 1, b[1])):
                android.append(m.group(1))
    if not android:
        print("   export_presets.cfg: no Android preset. Add one in Project > Export, then run this again.")
        return
    changed = False
    for preset in android:
        changed |= set_key(lines, preset + ".options", "gradle_build/use_gradle_build", "true")
        changed |= set_key(lines, preset + ".options", f"plugins/{ADDON}", "true")
    if changed:
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"   export_presets.cfg: Gradle build and plugin {'enabled' if changed else 'already enabled'} for {', '.join(android)}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("project", type=Path, help="Godot project directory")
    p.add_argument("--app-id", help="AdMob App ID (ca-app-pub-...~...)")
    p.add_argument("--interstitial", help="Interstitial ad unit ID")
    p.add_argument("--rewarded", help="Rewarded ad unit ID")
    g = p.add_mutually_exclusive_group()
    g.add_argument("--live-ads", dest="test_ads", action="store_false", default=None,
                   help="Use the real ad unit IDs (store builds only)")
    g.add_argument("--test-ads", dest="test_ads", action="store_true",
                   help="Use Google's test ad units")
    args = p.parse_args()

    project = args.project.resolve()
    if not (project / "project.godot").exists():
        sys.exit(f"error: {project} has no project.godot")

    configure_project_godot(project, args)
    configure_export_presets(project)

    if not (project / "android" / "build" / "build.gradle").exists():
        print("   note: Android build template not installed. In Godot: Project > Install Android Build Template.")
    if not (project / "android" / "google-services.json").exists():
        print("   note: android/google-services.json missing. Firebase Analytics and Crashlytics will be off.")


if __name__ == "__main__":
    main()
