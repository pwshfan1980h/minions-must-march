# Minions Must March

A Godot 4 Lemmings-inspired pixel-art puzzle game about little lanky skeleton minions doing unsafe civil engineering in crumbling dungeons.

## Current Status

Playable 12-level campaign, rebuilt as crisp pixel art (640x360, integer-scaled):

- Destructible bitmap terrain: dig through stone, build gold bone staircases, crumbling ledges, undiggable iron plate
- Four Lemmings-style skills: Block, Build (12 bricks, climbs as it lays), Dig (straight down until steel or air) and Featherfall (a permanent bone-feather float)
- Dungeon chambers over two hazards: the Styx and the miasma bog
- Deterministic 30Hz simulation with pause-and-assign and 1x-3x fast-forward
- Forgiving cursor: it snaps to the best skeleton under it for the chosen skill and labels what you're pointing at
- Lemmings-style bottom bar with skill tiles and a live minimap, level intro, result card and chamber select
- Sound feedback, captions, reduced motion and high contrast options
- Headless mechanics, campaign and solution-replay checks, plus an input-driven playtest bot

## Controls

- Pick a skill (click a tile or press `1`-`4`: Block, Build, Dig, Featherfall), then click a skeleton
- Clicking a blocker with Block selected releases it
- Pan: move the mouse to the screen edge, drag with right/middle mouse, `A`/`D` or arrows, mouse wheel, or click the minimap
- `Space`: pause (you can still assign skills while paused); `F`: cycle 1x/2x/3x speed; `R`: restart
- `Esc`: menu (sound, accessibility, chambers); `F4`: chamber select

## Open in Godot

Open this repository folder in Godot 4.x and run the main scene.

Run the automated checks with:

```bash
python3 scripts/tools/headless_feature_checks.py
godot --headless --path . -s tests/mechanics_check.gd
godot --headless --path . -s tests/campaign_smoke_check.gd
godot --headless --path . -s tests/level_solutions_check.gd
```

Watch the playtest bot beat a level with real mouse input (screenshots land in `tmp/bot`):

```bash
MMM_LEVEL=12 godot --path . -s scripts/tools/playtest_bot.gd
```

## Web Export

A non-threaded Godot Web export preset is included. Export locally with:

```bash
godot --headless --path . --export-release Web builds/web/index.html
```

Then serve the generated `builds/web/` folder from localhost for a quick smoke test:

```bash
cd builds/web
python3 -m http.server 8088
```

Open `http://localhost:8088/` in a browser. For LAN/device testing, use HTTPS because Godot Web requires a secure context outside localhost.
