class_name UiKit
extends RefCounted

# Drawing helpers shared by the HUD, the title and the map.

const Pal := preload("res://scripts/art/palette.gd")
const PixelFont := preload("res://scripts/art/pixel_font.gd")

const STAR := ["...#...", "..###..", "#######", ".#####.", "..###..", ".##.##.", ".#...#."]

static func panel(ci: CanvasItem, r: Rect2, fill := Pal.UI_PANEL, edge := Pal.UI_EDGE) -> void:
	ci.draw_rect(r.grow(1), Pal.INK)
	ci.draw_rect(r, edge)
	ci.draw_rect(r.grow(-1), fill)
	ci.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 1)), fill.lightened(0.14))
	# Clipped corners read as chiselled rather than boxy.
	for c in [r.position, Vector2(r.end.x - 1, r.position.y), Vector2(r.position.x, r.end.y - 1), r.end - Vector2.ONE]:
		ci.draw_rect(Rect2(c, Vector2.ONE), Pal.INK)

static func button(ci: CanvasItem, r: Rect2, text: String, hot: bool, accent := Pal.UI_EDGE, text_col := Pal.UI_TEXT) -> void:
	panel(ci, r, Pal.UI_PANEL_LIGHT if hot else Pal.UI_PANEL, Pal.GOLD if hot else accent)
	PixelFont.draw_text_centered(ci, r.get_center().x + 0.5, r.position.y + floorf((r.size.y - 7) * 0.5), text, Pal.GOLD if hot else text_col, 1, Pal.INK)

static func star(ci: CanvasItem, at: Vector2, filled: bool, scale := 1, pop := 0.0) -> void:
	var c := Pal.GOLD.lerp(Color.WHITE, pop) if filled else Pal.UI_EDGE.darkened(0.25)
	for y in 7:
		for x in 7:
			if STAR[y][x] == "#":
				ci.draw_rect(Rect2(at + Vector2(x, y) * scale, Vector2.ONE * scale), c if not filled or y > 2 else c.lightened(0.25))

static func stars(ci: CanvasItem, at: Vector2, count: int, scale := 1, gap := 2) -> void:
	for i in 3:
		star(ci, at + Vector2(i * (7 * scale + gap), 0), i < count, scale)

static func cursor(ci: CanvasItem, p: Vector2) -> void:
	const ARROW := ["X.....", "XX....", "XOX...", "XOOX..", "XOOOX.", "XOOOOX", "XOOXXX", "XXXOX.", "...XOX", "....X."]
	p = p.round()
	for y in ARROW.size():
		for x in 6:
			var ch: String = ARROW[y][x]
			if ch != ".":
				ci.draw_rect(Rect2(p.x + x, p.y + y, 1, 1), Pal.INK if ch == "X" else Pal.UI_TEXT)
