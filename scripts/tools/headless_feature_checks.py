#!/usr/bin/env python3
"""Fast source-level regression checks for Minions Must March.

These run without Godot. They guard the design contracts of the pixel-art
rebuild: the 640x360 pixel pipeline, bitmap terrain with no physics bodies,
forgiving cursor selection, the Lemmings-style HUD, the two hazards, and the
audio/accessibility hooks.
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


def test_pixel_art_pipeline() -> None:
    project = read("project.godot")
    require('run/main_scene="res://scenes/GameRoot.tscn"' in project, "main scene should launch directly into GameRoot")
    require("window/size/viewport_width=640" in project and "window/size/viewport_height=360" in project, "logical resolution should be 640x360")
    require('window/stretch/mode="viewport"' in project and 'window/stretch/scale_mode="integer"' in project, "pixels should scale by whole numbers")
    require("default_texture_filter=0" in project, "textures should use nearest filtering")
    atlas = read("scripts/art/sprite_atlas.gd")
    for anim in ["walk", "fall", "float", "block", "build", "shrug", "dig", "splat", "exit", "drown"]:
        require(f'"{anim}"' in atlas, f"sprite atlas is missing the {anim} animation")
    require("_outline(" in atlas, "sprites should get a generated outline")


def test_bitmap_terrain_without_physics() -> None:
    terrain = read("scripts/terrain/terrain_map.gd")
    skeleton = read("scripts/minions/skeleton.gd")
    require("func carve_row" in terrain and "func add_brick" in terrain, "terrain must support digging and building")
    require("CRUMBLE_FUSE_TICKS" in terrain, "crumbling terrain should run on a sim-tick fuse")
    for token in ["CharacterBody2D", "StaticBody2D", "move_and_slide", "test_move"]:
        require(token not in skeleton + terrain, f"gameplay should not rely on physics ({token})")
    require("const SAFE_FALL := 72" in skeleton, "safe fall height is part of the level design contract")
    require("BRICKS := 12" in skeleton, "builders lay 12 bricks")


def test_fixed_rate_sim_and_speed() -> None:
    minions = read("scripts/minions/minion_root.gd")
    root = read("scripts/core/game_root.gd")
    require("const TICK := 1.0 / 30.0" in minions, "the sim should tick at a fixed 30Hz")
    require("Engine.time_scale" not in root + minions, "fast-forward should run extra sim ticks, not scale engine time")


def test_forgiving_selection() -> None:
    minions = read("scripts/minions/minion_root.gd")
    ui = read("scripts/ui/game_ui.gd")
    require("func pick(" in minions and "is_valid_target(s, job)" in minions, "cursor should prefer skeletons that can take the skill")
    require("prefer_dir" in minions, "cursor should break ties by recent mouse direction")
    require("set_target_affordance" not in minions, "per-skeleton target rings should be gone")
    require('"blocker"' in minions and "release_blocker" in minions, "clicking a blocker with BLOCK releases it")
    require("_invalid_marks" in ui, "invalid clicks should show a mark")


def test_lemmings_style_hud() -> None:
    ui = read("scripts/ui/game_ui.gd")
    for token in ["MINIMAP", "_draw_minimap", "_minimap_jump", "_draw_intro", "_draw_result", "_draw_menu", "_draw_levels"]:
        require(token in ui, f"HUD is missing {token}")
    for key in ["KEY_1", "KEY_2", "KEY_3", "KEY_4", "KEY_SPACE", "KEY_F", "KEY_R", "KEY_ESCAPE", "KEY_F4"]:
        require(key in ui, f"HUD should bind {key}")
    root = read("scripts/core/game_root.gd")
    require("EDGE_SCROLL_MARGIN" in root, "camera should edge-scroll")
    require("camera_drag_requested" in ui + root, "camera should drag with right/middle mouse")


def test_hazards_and_dungeon_setting() -> None:
    levels = read("scripts/core/level_state.gd")
    hazards = re.findall(r'"hazard": "(\w+)"', levels)
    require(len(hazards) == 12, "every level should declare its hazard")
    require("styx" in hazards and "miasma" in hazards, "the campaign should mix Styx and miasma chambers")
    pool = read("scripts/terrain/hazard_pool.gd")
    require('kind == "styx"' in pool and "_hands" in pool, "Styx chambers keep their grasping hands")
    background = read("scripts/terrain/background.gd")
    for token in ["_paint_arch", "_paint_pillar", "_torches", "_windows"]:
        require(token in background, f"dungeon backdrop missing {token}")


def test_audio_assets_and_hooks() -> None:
    sfx = read("scripts/audio/sfx_player.gd")
    for path in re.findall(r'preload\("res://([^"]+)"\)', sfx):
        require((ROOT / path).exists(), f"missing audio asset {path}")
    minions = read("scripts/minions/minion_root.gd")
    for sound in ["bone_clack", "builder_snap", "digger_crack", "feather_chime", "blocker_brace", "exit_rescue", "styx_impact", "bone_splash", "portal_whoosh"]:
        require(f'"{sound}"' in minions, f"sim should trigger {sound}")


def test_accessibility_settings() -> None:
    ui = read("scripts/ui/game_ui.gd")
    for key in ["high_contrast", "reduced_motion", "sound_captions", "user://settings.cfg"]:
        require(key in ui, f"settings should keep {key}")
    require("set_accessibility_settings" in read("scripts/terrain/terrain_map.gd"), "high contrast should repaint terrain")


def main() -> None:
    tests = [value for name, value in sorted(globals().items()) if name.startswith("test_") and callable(value)]
    for test in tests:
        test()
        print(f"PASS {test.__name__}")
    print(f"PASS: {len(tests)} feature checks")


if __name__ == "__main__":
    main()
