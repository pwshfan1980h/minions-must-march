shader_type canvas_item;
render_mode unshaded;

uniform float open = 1.0;
uniform bool plain = false;

// Signed distance to a coffin outline, wide at the shoulders.
float coffin(vec2 p) {
	float shoulder = -0.18;
	float half_w = p.y < shoulder ? mix(0.30, 0.52, clamp((p.y + 1.0) / (shoulder + 1.0), 0.0, 1.0)) : mix(0.52, 0.26, clamp((p.y - shoulder) / (1.0 - shoulder), 0.0, 1.0));
	return max(abs(p.x) - half_w, abs(p.y) - 1.0);
}

void fragment() {
	vec2 p = (floor(UV * vec2(640.0, 360.0)) + 0.5 - vec2(320.0, 170.0)) / 180.0;
	if (plain) {
		COLOR = vec4(0.03, 0.02, 0.045, 1.0 - open);
	} else {
		float size = open * open * 5.2 + 0.0001;
		float d = coffin(p / size) * size;
		vec3 ink = vec3(0.03, 0.02, 0.045);
		float rim = step(d, 0.045) * step(0.001, open);
		COLOR = vec4(mix(ink, vec3(0.62, 0.40, 0.16), rim), d > 0.0 ? 1.0 : 0.0);
	}
}
