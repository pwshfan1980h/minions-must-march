# Minions Must March

A Godot 4 Lemmings-like in pixel art. Little lanky skeletons march, on the beat, into anything. You hand out jobs and get enough of them home.

24 chambers in six places, eight skills, and a different song in every chamber.

## The game

- **Bitmap terrain, pixel by pixel.** Every tool removes exactly the pixels its brush touches, and the debris that flies out is those pixels.
- **Eight skills:** Block, Build, Dig, Feather, Tunnel, Mine, Climb, Blast. Each is introduced in a chamber of its own.
- **Six places:** the Old Crypt, Blackwater Wood, Gloamcap Grotto, Ember Foundry, Frostbound Pass and Hallowmere, each with its own backdrop, ground, scenery and hazard.
- **Everything marches in time.** Two footsteps to a beat; skeletons arrive on beats, picks strike on beats, bricks and rescues play notes in the song's key, and lamps, windows and gears pulse with it.
- **Stars.** One for the target, three for (nearly) everyone. Three cleared chambers open the next place, so one hard puzzle never blocks the road.
- **Help that stays out of the way:** ghost previews of what a tool will do, rewind, single-step, a magnifier, and pause-and-assign.

## Controls

| | |
|---|---|
| Pick a skill, then click a skeleton | tiles or `1`-`8` (`Tab` cycles) |
| Release a blocker | click it with Block selected |
| Pause (you can still assign) | `Space` |
| Step one tick | `.` |
| Rewind 5 seconds | `Z` or `Backspace` |
| Speed | `F` |
| Magnifier | hold `Shift` |
| Look around | screen edges, `A`/`D`, arrows, wheel, drag with right/middle mouse, or the minimap |
| Restart, menu | `R`, `Esc` |

The menu has volume, reduced motion, high contrast and sound captions.

## Open in Godot

Needs **Godot 4.8**. Open this folder and run the project.

## Checks

```bash
python3 scripts/tools/headless_feature_checks.py
godot --headless --path . -s tests/mechanics_check.gd         # every skill, traps, rewind
godot --headless --path . -s tests/campaign_smoke_check.gd    # every chamber is well formed
godot --headless --path . -s tests/level_solutions_check.gd   # every chamber can be won with 3 stars, and is lost if ignored
```

The playtest bot plays chambers through the real HUD with key presses and clicks, and leaves screenshots:

```bash
MMM_LEVELS=12 MMM_BOT_OUT=tmp/bot godot --path . -s scripts/tools/playtest_bot.gd
```

Whole-chamber pictures, and the map's thumbnails:

```bash
MMM_LEVELS=5,6 MMM_AT=20 MMM_OUT=tmp/levels godot --path . -s scripts/tools/render_levels.gd
MMM_THUMBS=1 godot --path . -s scripts/tools/render_levels.gd
```

## Making things

- Chambers: `scripts/levels/campaign.gd`, described in [docs/level-format.md](docs/level-format.md). Add a solution to `tests/solutions.gd` too.
- Art is generated: `tools/art/make_backdrops.py`, `make_tiles.py`, `make_props.py` (Python with numpy and Pillow). Skeleton animations are drawn in `scripts/art/sprite_atlas.gd`.
- Music and sound are generated: songs are written in `tools/audio/songbook.py` and rendered by `make_music.py`; effects by `make_sfx.py`. Acoustic instruments use the FluidR3 GM soundfont (MIT). `win.ogg` and `lose.ogg` are kept as rendered; the current script does not rebuild them.

## Web export

```bash
mkdir -p builds/web
godot --headless --path . --export-release Web builds/web/index.html
python3 -m http.server 8088 -d builds/web
```

Then open `http://localhost:8088/`. Pushing to `main` builds and deploys to GitHub Pages.
