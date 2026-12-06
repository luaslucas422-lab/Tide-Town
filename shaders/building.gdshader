// Pastel building with a window grid; windows glow at night.
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.9, 0.7, 0.7);
uniform float night = 0.0;
uniform float seed = 0.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float roof = step(0.5, wnorm.y);
	float horiz = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
	vec2 cell = vec2(horiz / 2.6, (wpos.y - 1.5) / 3.2);
	vec2 f = fract(cell);
	float win = step(0.22, f.x) * step(f.x, 0.78) * step(0.28, f.y) * step(f.y, 0.82);
	win *= (1.0 - roof) * step(1.0, cell.y);
	float rnd = fract(sin(dot(floor(cell) + vec2(seed, seed * 1.7), vec2(41.3, 289.1))) * 15731.7);
	vec3 glass = vec3(0.12, 0.25, 0.38);
	vec3 col = mix(base_color, glass, win * 0.85);
	col = mix(col, base_color * 0.75, roof);
	// ground floor stripe (shop fronts)
	float shop = (1.0 - roof) * step(wpos.y, 4.2) * step(1.8, wpos.y) * step(0.12, fract(horiz / 4.0));
	col = mix(col, vec3(0.2, 0.25, 0.3), shop * 0.7);
	ALBEDO = col;
	ROUGHNESS = mix(0.9, 0.15, win);
	SPECULAR = mix(0.2, 0.6, win);
	EMISSION = (win * step(0.45, rnd) + shop * 0.6) * night * vec3(1.0, 0.8, 0.45) * 1.4;
}
