#!/usr/bin/env python3
"""Bake terrain tile sheets into assets/art/tiles_<place>.png."""
import sys
from pathlib import Path
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent))
from tiles import PLACES
OUT = Path(__file__).resolve().parents[2] / "assets/art"
for name in sys.argv[1:] or PLACES:
    cols = PLACES[name]()
    sheet = Image.new("RGBA", (64 * len(cols), 64))
    for i, c in enumerate(cols):
        sheet.paste(c.image(), (i * 64, 0))
    sheet.save(OUT / f"tiles_{name}.png")
