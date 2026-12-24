# Level format

Chambers live in `scripts/levels/campaign.gd`. The world is 320 px tall and at least 640 wide; the hazard's surface is at `y = 298`.

## Numbers to design with

| | |
|---|---|
| Step up / down | 5 px / 3 px |
| Safe fall | 72 px, counting anything dug away below |
| Builder | rises 24 px over 50 px; spans a level gap of about 44 px |
| Tunnel | 17 px tall, level, stops 12 px after the wall ends |
| Mine | 1 px down per px |
| Blast | 17 px radius, centred 8 px above the feet |
| March | 10 px per beat of the chamber's song |

## Keys

- `name`, `biome` (crypt, forest, grotto, foundry, frost, hallow), `hazard` (styx, blackwater, miasma, magma, icewater, moor), `width`, `hint`
- `minions`, `rescue_required` (one star), `par` (three stars); two stars is half way
- `spawn_position`, `spawn_direction`, `spawn_beats` (beats between arrivals), `extra_hatches: [[Vector2, dir], ...]`, `exit_position` (snapped to the ground)
- Charges: `blockers`, `builders`, `diggers`, `featherfalls`, `tunnelers`, `miners`, `climbers`, `blasters`
- `new_tool`: shows the skill card. A chamber may not hand out a skill before it has been introduced.
- `start_job`: the skill selected at the start
- `lifts: [[x, y, w, h], ...]` uplights; `traps: [[x, y], ...]` jaws
- `markers: [[kind, x, y], ...]` a faint arrow where a new skill belongs

## Terrain shapes

Painted in order into a one-byte-per-pixel mask. Materials: `stone`, `rock` (natural, slightly weathered), `steel` (indestructible), `crumble` (falls 12 seconds after the first footstep).

| Shape | Arguments |
|---|---|
| `rect` | x, y, w, h, material |
| `ground` | x0, x1, top, material: a mass running down past the hazard |
| `slope` | x0, y0, x1, y1, thickness, material |
| `poly` | material, [x, y, x, y, ...] |
| `cut` | x, y, w, h: removes a box |
| `cave` | cx, cy, rx, ry: removes a rough ellipse with a flat floor |
| `roof` | depth, roughness, material |
| `pillar` | x, top |

## Things that bite

- Bounced crowds walk off open edges. An 8 px kerb turns them back.
- Followers fall further than the first skeleton after a dig; measure from the top of the crowd's floor.
- Run `tests/level_solutions_check.gd` with `MMM_ONLY=12 MMM_TRACE=1` to see who is where.
