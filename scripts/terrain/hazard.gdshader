shader_type canvas_item;
render_mode unshaded;

// The liquid along the bottom of every chamber: a rippling surface with a
// bright skin, dithered depth bands, and a mirrored, broken-up reflection of
// the scene above it. Drawn on a quad that starts `head` px above the surface.

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec4 deep : source_color;
uniform vec4 mid : source_color;
uniform vec4 skin : source_color;
uniform vec4 froth : source_color;
uniform float mirror = 0.3;
uniform float flow = 6.0;
uniform float wave = 1.0;
uniform float head = 8.0;
uniform float time = 0.0;
uniform float beat = 0.0; // swells the surface on every other beat
uniform vec2 quad = vec2(720.0, 30.0);
uniform vec2 impacts[6]; // x, age (negative = unused)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float bayer(ivec2 p) {
	ivec2 q = ivec2(p.x & 3, p.y & 3);
	int v = ((q.x ^ q.y) & 1) * 8 + (q.y & 1) * 4 + (((q.x ^ q.y) >> 1) & 1) * 2 + ((q.y >> 1) & 1);
	return (float(v) + 0.5) / 16.0;
}

float surface(float x) {
	float y = (sin(x * 0.07 + time * 1.8) * 1.2 + sin(x * 0.021 - time * 1.1) + sin(x * 0.11) * beat * 1.8) * wave;
	for (int i = 0; i < 6; i++) {
		float age = impacts[i].y;
		if (age >= 0.0 && age < 1.6) {
			float d = abs(x - impacts[i].x);
			y += sin(d * 0.5 - age * 12.0) * 3.4 * exp(-d * 0.05) * (1.0 - age / 1.6);
		}
	}
	return floor(y + 0.5);
}

void fragment() {
	vec2 p = floor(UV * quad);
	float depth = p.y - head - surface(p.x);
	if (depth < 0.0) {
		COLOR = vec4(0.0);
	} else {
		ivec2 ip = ivec2(p);
		vec3 c;
		float n = hash(vec2(floor((p.x + time * flow) / 7.0), floor(p.y / 2.0)));
		if (depth < 1.0) {
			c = froth.rgb * ((n > 0.35 ? 1.0 : 0.72) + beat * 0.25);
		} else if (depth < 3.0) {
			c = skin.rgb;
		} else {
			float t = clamp((depth - 3.0) / 15.0, 0.0, 1.0);
			t = floor(t * 4.0 + bayer(ip)) / 4.0;
			c = mix(mid.rgb, deep.rgb, t);
			// Slow bands of current.
			float band = hash(vec2(floor((p.x + time * flow * (1.0 + mod(floor(p.y / 3.0), 3.0) * 0.4)) / 11.0), floor(p.y / 3.0)));
			if (band > 0.86) c = mix(c, skin.rgb, 0.55);
		}
		if (mirror > 0.0 && depth >= 1.0) {
			float ripple = sin(p.y * 1.7 + time * 3.0 + p.x * 0.05) * (0.6 + depth * 0.12);
			vec2 at = SCREEN_UV + vec2(floor(ripple + 0.5), -(depth * 3.2 + 2.0)) * SCREEN_PIXEL_SIZE;
			vec3 r = textureLod(screen, at, 0.0).rgb;
			float fade = mirror * (1.0 - depth / 34.0);
			c = mix(c, r * vec3(0.72, 0.80, 0.88) + skin.rgb * 0.12, clamp(fade, 0.0, 1.0));
		}
		COLOR = vec4(c, 1.0);
	}
}
