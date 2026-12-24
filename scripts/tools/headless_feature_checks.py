#!/usr/bin/env python3
"""Fast source-level checks for Minions Must March. No Godot needed.

They guard the contracts that are easy to break by accident: the 640x360 pixel
pipeline, bitmap terrain without physics, a fixed-rate sim, a wordless title,
and every asset a script names being on disk. Behaviour is covered in tests/.
"""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def test_pixel_pipeline() -> None:
    project = read("project.godot")
    require('run/main_scene="res://scenes/TitleScreen.tscn"' in project, "the game opens on the title screen")
    require("viewport_width=640" in project and "viewport_height=360" in project, "the logical resolution is 640x360")
    require('stretch/scale_mode="integer"' in project, "pixels scale by whole numbers")
    require("default_texture_filter=0" in project, "textures use nearest filtering")


def test_no_physics() -> None:
    source = read("scripts/minions/skeleton.gd") + read("scripts/terrain/terrain_map.gd") + read("scripts/minions/minion_root.gd")
    for token in ["CharacterBody2D", "StaticBody2D", "move_and_slide", "Engine.time_scale"]:
        require(token not in source, f"the sim must not rely on {token}")
    require("const TICK := 1.0 / 30.0" in source, "the sim ticks at a fixed 30Hz")


def test_title_has_no_name() -> None:
    code = "\n".join(line.split("#")[0] for line in read("scripts/ui/title_screen.gd").splitlines())
    require("minions must march" not in code.lower(), "the title screen does not show the game's name")


def test_named_assets_exist() -> None:
    for script in (ROOT / "scripts").rglob("*.gd"):
        for path in re.findall(r'"res://([^"%]+\.\w+)"', script.read_text(encoding="utf-8")):
            require((ROOT / path).exists(), f"{script.name} names a missing file: {path}")


def test_every_chamber_has_its_files() -> None:
    count = len(re.findall(r'^\t(\d+): \{', read("scripts/levels/campaign.gd"), re.M))
    require(count == 24, f"expected 24 chambers, found {count}")
    for n in range(1, count + 1):
        require((ROOT / f"assets/audio/music/song_{n:02d}.ogg").exists(), f"chamber {n} has no song")
        require((ROOT / f"assets/art/thumbs/level_{n:02d}.png").exists(), f"chamber {n} has no map picture")


def main() -> None:
    tests = [value for name, value in sorted(globals().items()) if name.startswith("test_") and callable(value)]
    for test in tests:
        test()
        print(f"PASS {test.__name__}")
    print(f"PASS: {len(tests)} feature checks")


if __name__ == "__main__":
    main()
