// Tide Town ocean: waves + fresnel + pixel foam. Wave maths must match Game.wave_height().
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform float tide = 0.0;
uniform float wtime = 0.0;
uniform float amp = 0.3;
uniform float night = 0.0;
uniform float dark = 0.0;
uniform vec3 deep_color : source_color = vec3(0.01, 0.16, 0.30);
uniform vec3 shallow_color : source_color = vec3(0.10, 0.62, 0.66);

varying vec3 wpos;

float shore_z() { return (tide - 1.5) / 0.06; }

float wave(vec2 p) {
	float x = p.x;
	float z = p.y;
	float f = clamp((shore_z() - z) / 15.0, 0.15, 1.0);
	return amp * f * (sin(x * 0.08 + wtime * 1.1) * 0.5
		+ sin(z * 0.13 - wtime * 1.4 + x * 0.03) * 0.35
		+ sin((x + z) * 0.21 + wtime * 2.0) * 0.15);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = wave(w.xz);
	float e = 0.6;
	float hx = wave(w.xz + vec2(e, 0.0));
	float hz = wave(w.xz + vec2(0.0, e));
	VERTEX.y += h;
	NORMAL = normalize(vec3(h - hx, e, h - hz));
	wpos = w + vec3(0.0, h, 0.0);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	float dist = shore_z() - wpos.z;
	float depth01 = clamp(dist / 45.0, 0.0, 1.0);
	vec3 col = mix(shallow_color, deep_color, depth01);
	// pixel foam: snapped to a 1/3 m grid so it reads as chunky pixels
	vec2 cell = floor(wpos.xz * 3.0);
	float n = hash(cell + floor(wtime * 2.0) * 0.0);
	float n2 = hash(cell + vec2(floor(wtime * 4.0), 0.0));
	float band = 1.0 - smoothstep(0.0, 3.0 + 1.5 * sin(wtime * 1.3 + wpos.x * 0.15), dist);
	float foam = step(0.62 - band * 0.6, n) * band;
	float crest = smoothstep(0.35, 0.8, (wpos.y - tide) / max(amp, 0.05));
	foam = max(foam, step(0.9 - crest * 0.25, n2) * crest * step(0.5, amp));
	float lightk = mix(1.0, 0.22, night) * (1.0 - dark * 0.45);
	ALBEDO = mix(col, vec3(0.96, 0.98, 1.0), foam) * lightk;
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO += fres * vec3(0.22, 0.32, 0.42) * lightk;
	ALPHA = clamp(mix(0.55, 0.97, clamp(depth01 * 3.0 + fres + foam, 0.0, 1.0)), 0.0, 1.0);
}
