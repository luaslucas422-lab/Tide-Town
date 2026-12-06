// Asphalt with a dashed centre line. axis 0 = road runs along X, 1 = along Z.
shader_type spatial;

uniform float axis = 0.0;
uniform float center = 0.0;
uniform float night = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float along = mix(wpos.x, wpos.z, axis);
	float across = mix(wpos.z, wpos.x, axis) - center;
	vec3 col = vec3(0.17, 0.17, 0.19);
	float n = fract(sin(dot(floor(wpos.xz * 5.0), vec2(12.9, 78.2))) * 43758.5);
	col *= 0.9 + n * 0.15;
	float dash = step(abs(across), 0.12) * step(0.5, fract(along / 6.0));
	col = mix(col, vec3(1.0, 0.82, 0.2), dash);
	float edge = step(abs(abs(across) - 4.4), 0.1);
	col = mix(col, vec3(0.9), edge);
	ALBEDO = col;
	ROUGHNESS = 0.85;
	EMISSION = dash * night * vec3(0.3, 0.25, 0.05);
}
