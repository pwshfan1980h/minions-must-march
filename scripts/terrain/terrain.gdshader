shader_type canvas_item;
render_mode unshaded;

// Paints the material mask. `mask` is the live level (one byte per pixel);
// `original` is the untouched level, used to dress only natural surfaces and
// to show a dark cut face where something was dug out of deep ground.
//
// tiles: 64px wide columns: stone, rock, iron, crumble, dressing, relief.
// The dressing column holds the top fringe (grass, frost, moss) in rows 0-15:
// rows 0-3 stick up above the ground, rows 4-15 lie on it. Rows 16-31 are the
// strands that hang under overhangs.

uniform sampler2D mask : filter_nearest, repeat_disable;
uniform sampler2D tiles : filter_nearest, repeat_disable;
uniform sampler2D original : filter_nearest, repeat_disable;
uniform vec4 ambient : source_color = vec4(0.5, 0.5, 0.6, 1.0);
uniform vec4 rim : source_color = vec4(0.8, 0.85, 1.0, 1.0);
uniform vec4 core : source_color = vec4(0.1, 0.09, 0.13, 1.0); // what deep ground fades to
uniform vec4 hazard_glow : source_color = vec4(0.4, 0.8, 0.7, 1.0);
uniform float hazard_y = 298.0;
uniform float ember = 0.0;
uniform vec4 accent : source_color = vec4(0.6, 0.7, 1.0, 1.0);
uniform float beat = 0.0;   // 1 on the beat, fading
uniform int beat_side = 0; // which half of the dance floor is lit
uniform bool high_contrast = false;
uniform int light_count = 0;
uniform vec4 lights[16];
uniform vec4 light_colors[16] : source_color;

const vec4 INK = vec4(0.055, 0.043, 0.075, 1.0);

int mat_at(ivec2 p, ivec2 size) {
	if (p.x < 0 || p.x >= size.x || p.y < 0 || p.y >= size.y) return 2;
	return int(texelFetch(mask, p, 0).r * 255.0 + 0.5);
}

int orig_at(ivec2 p, ivec2 size) {
	if (p.x < 0 || p.x >= size.x || p.y < 0 || p.y >= size.y) return 2;
	return int(texelFetch(original, p, 0).r * 255.0 + 0.5);
}

float bayer(ivec2 p) {
	ivec2 q = ivec2(p.x & 3, p.y & 3);
	int v = ((q.x ^ q.y) & 1) * 8 + (q.y & 1) * 4 + (((q.x ^ q.y) >> 1) & 1) * 2 + ((q.y >> 1) & 1);
	return (float(v) + 0.5) / 16.0;
}

vec4 tile(int column, ivec2 p) {
	return texelFetch(tiles, ivec2(column * 64 + (p.x & 63), p.y & 63), 0);
}

vec3 light_at(vec2 p, ivec2 ip) {
	vec3 sum = ambient.rgb;
	for (int i = 0; i < light_count; i++) {
		float d = distance(p, lights[i].xy) / lights[i].z;
		float f = clamp(1.0 - d, 0.0, 1.0);
		f = f * f * lights[i].w;
		// Banded, dithered falloff: light reads as pixels, not as a gradient.
		f = floor(f * 7.0 + bayer(ip)) / 7.0;
		sum += light_colors[i].rgb * f * 1.5;
	}
	float up = clamp((p.y - (hazard_y - 62.0)) / 62.0, 0.0, 1.0);
	up = floor(up * up * 5.0 + bayer(ip)) / 5.0;
	sum += hazard_glow.rgb * up * 0.34;
	return sum;
}

void fragment() {
	ivec2 size = textureSize(mask, 0);
	ivec2 p = ivec2(floor(UV * vec2(size)));
	int m = mat_at(p, size);
	vec2 fp = vec2(p) + 0.5;

	if (m == 0) {
		// Fringe that grows up out of untouched ground.
		int below = 0;
		for (int k = 1; k <= 4; k++) {
			int mb = mat_at(p + ivec2(0, k), size);
			if (mb != 0) { below = (mb == 1 || mb == 5) && orig_at(p + ivec2(0, k), size) == mb && orig_at(p + ivec2(0, k - 1), size) == 0 ? k : 0; break; }
		}
		vec4 c = vec4(0.0);
		if (below > 0) {
			c = texelFetch(tiles, ivec2(4 * 64 + (p.x & 63), 4 - below), 0);
		}
		// Strands under overhangs.
		if (c.a < 0.5) {
			for (int k = 1; k <= 14; k++) {
				int ma = mat_at(p - ivec2(0, k), size);
				if (ma != 0) {
					if ((ma == 5 || ma == 1) && orig_at(p - ivec2(0, k - 1), size) == 0) {
						c = texelFetch(tiles, ivec2(4 * 64 + (p.x & 63), 16 + k), 0);
					}
					break;
				}
			}
		}
		if (c.a > 0.5) {
			COLOR = vec4(c.rgb * light_at(fp, p), 1.0);
		} else {
			// Dark cut face where deep ground was dug away.
			int o = orig_at(p, size);
			bool deep = (o == 1 || o == 5)
				&& orig_at(p + ivec2(0, 13), size) != 0 && orig_at(p - ivec2(0, 13), size) != 0
				&& orig_at(p + ivec2(13, 0), size) != 0 && orig_at(p - ivec2(13, 0), size) != 0;
			bool edge = mat_at(p + ivec2(1, 0), size) != 0 || mat_at(p - ivec2(1, 0), size) != 0
				|| mat_at(p + ivec2(0, 1), size) != 0 || mat_at(p - ivec2(0, 1), size) != 0;
			if (deep) {
				vec3 cut = tile(o == 5 ? 1 : 0, p).rgb * 0.30;
				COLOR = vec4(edge ? INK.rgb : cut * (0.6 + 0.5 * light_at(fp, p)), 1.0);
			} else if (edge) {
				COLOR = vec4(INK.rgb, 0.85);
			} else {
				COLOR = vec4(0.0);
			}
		}
	} else {
		int dt = 12; // distance to air above
		for (int k = 1; k <= 12; k++) { if (mat_at(p - ivec2(0, k), size) == 0) { dt = k - 1; break; } }
		int db = 4;
		for (int k = 1; k <= 4; k++) { if (mat_at(p + ivec2(0, k), size) == 0) { db = k - 1; break; } }
		int dl = 4;
		for (int k = 1; k <= 4; k++) { if (mat_at(p - ivec2(k, 0), size) == 0) { dl = k - 1; break; } }
		int dr = 4;
		for (int k = 1; k <= 4; k++) { if (mat_at(p + ivec2(k, 0), size) == 0) { dr = k - 1; break; } }

		// How deep inside the mass this pixel sits (0 at the skin, 1 far in).
		float buried = 0.0;
		for (int ring = 1; ring <= 4; ring++) {
			int r = ring * 8 - 1;
			int d = (r * 7) / 10;
			int hits = 0;
			hits += mat_at(p + ivec2(r, 0), size) != 0 ? 1 : 0;
			hits += mat_at(p - ivec2(r, 0), size) != 0 ? 1 : 0;
			hits += mat_at(p + ivec2(0, r), size) != 0 ? 1 : 0;
			hits += mat_at(p - ivec2(0, r), size) != 0 ? 1 : 0;
			hits += mat_at(p + ivec2(d, d), size) != 0 ? 1 : 0;
			hits += mat_at(p + ivec2(-d, d), size) != 0 ? 1 : 0;
			hits += mat_at(p + ivec2(d, -d), size) != 0 ? 1 : 0;
			hits += mat_at(p + ivec2(-d, -d), size) != 0 ? 1 : 0;
			if (hits == 8) buried += 0.25; else break;
		}

		vec3 c;
		if (m == 3) {
			// Bone bricks: gold on top so the player's work always stands out.
			bool seam = ((p.x + (p.y >> 1) * 3) % 6) == 0;
			c = dt == 0 ? vec3(1.0, 0.90, 0.62) : (db == 0 ? vec3(0.55, 0.35, 0.14) : (seam ? vec3(0.72, 0.48, 0.18) : vec3(0.95, 0.71, 0.27)));
			vec3 l = max(light_at(fp, p), vec3(0.82));
			COLOR = vec4(min(c * l, vec3(1.0)), 1.0);
		} else {
			int column = m == 5 ? 1 : (m == 2 ? 2 : (m == 4 ? 3 : 0));
			c = tile(column, p).rgb;
			bool natural = (m == 1 || m == 5) && orig_at(p - ivec2(0, dt + 1), size) == 0;
			bool dressed = false;
			if (natural && dt < 12) {
				vec4 dress = texelFetch(tiles, ivec2(4 * 64 + (p.x & 63), 4 + dt), 0);
				if (dress.a > 0.5) { c = dress.rgb; dressed = true; }
			}
			// Edges: lit top, shaded belly and sides, dark core.
			if (dt == 0) {
				c = high_contrast ? vec3(0.96, 0.92, 0.85) : mix(c, rim.rgb, dressed ? 0.25 : 0.42);
			} else if (dt == 1 && !dressed) {
				c = mix(c, rim.rgb, 0.14);
			} else if (db == 0) {
				c *= 0.42;
			} else if (db == 1) {
				c *= 0.68;
			} else if (dl == 0 || dr == 0) {
				c *= dl == 0 ? 0.85 : 0.6;
			}
			float dark = floor(buried * 5.0 + bayer(p) * 0.9) / 5.0;
			c = mix(c, core.rgb, 0.90 * dark);
			vec3 l = light_at(fp, p);
			if (high_contrast) l = max(l, vec3(0.9));
			c *= l;
			// The dance floor: walkable edges light up in alternate tiles.
			if (dt < 5 && m != 4) {
				bool lit = ((p.x / 20) & 1) == beat_side;
				float edge_gap = float((p.x % 20 == 0) ? 0 : 1);
				float depth_fade = dt == 0 ? 1.0 : (dt == 1 ? 0.55 : (dt < 4 ? 0.26 : 0.12));
				if (lit) c += accent.rgb * beat * depth_fade * edge_gap * 0.62;
			}
			if (m == 4 && ember > 0.0) {
				float crack = step(tile(3, p).r, 0.24);
				c += vec3(1.0, 0.42, 0.12) * ember * (0.18 + 0.75 * crack);
			}
			COLOR = vec4(min(c, vec3(1.0)), 1.0);
		}
	}
}
