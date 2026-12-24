shader_type canvas_item;
render_mode unshaded;

// A round 3x magnifier over whatever the game has drawn so far.

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec2 centre = vec2(0.5);
uniform float size = 108.0;

void fragment() {
	vec2 d = floor(UV * size) + 0.5 - size * 0.5;
	if (length(d) > size * 0.5) {
		COLOR = vec4(0.0);
	} else {
		vec2 px = floor(d / 3.0 + 0.5);
		COLOR = vec4(textureLod(screen, centre + px * SCREEN_PIXEL_SIZE, 0.0).rgb, 1.0);
	}
}
