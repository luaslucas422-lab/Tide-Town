// Beach sand with pixel grain; darker where it is wet.
shader_type spatial;
render_mode cull_disabled;

uniform float tide = 0.0;
uniform float night = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 sand = vec3(0.70, 0.54, 0.31);   // linear-space sand
	float g = hash(floor(wpos.xz * 6.0));
	sand *= 0.92 + g * 0.12;
	float wet = 1.0 - smoothstep(tide + 0.05, tide + 0.6, wpos.y);
	sand = mix(sand, vec3(0.36, 0.27, 0.15), wet * 0.85);
	// rocks / shells speckles
	sand = mix(sand, vec3(1.0, 0.95, 0.9), step(0.985, g));
	ALBEDO = sand * COLOR.rgb;
	ROUGHNESS = mix(0.95, 0.35, wet);
}
