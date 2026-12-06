shader_type spatial;

uniform float half_size = 12.0;
uniform vec3 check : source_color = vec3(0.82, 0.50, 0.58);
uniform vec3 cloth : source_color = vec3(0.82, 0.79, 0.77);
uniform vec3 grass_a : source_color = vec3(0.58, 0.82, 0.49);
uniform vec3 grass_b : source_color = vec3(0.54, 0.78, 0.45);

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// box-filtered stripe, so the gingham never shimmers in the distance
float stripe(float x) {
	float w = max(fwidth(x), 0.0005);
	vec2 e = vec2(x - 0.5 * w, x + 0.5 * w);
	vec2 i = floor(e * 0.5) + max(e * 0.5 - floor(e * 0.5) - 0.5, 0.0) * 2.0;
	return clamp((i.y - i.x) / w, 0.0, 1.0);
}

void fragment() {
	float edge = max(abs(wp.x), abs(wp.z));
	float s = (stripe(wp.x) + stripe(wp.z)) * 0.5;
	vec3 blanket = mix(cloth, check, s * 0.75);
	float hem = smoothstep(half_size - 0.42, half_size - 0.4, edge);
	blanket = mix(blanket, check, hem * 0.9);
	float big = step(0.5, fract((floor(wp.x / 3.0) + floor(wp.z / 3.0)) * 0.5));
	vec3 grass = mix(grass_a, grass_b, big);
	float on = 1.0 - smoothstep(half_size - 0.03, half_size + 0.03, edge);
	ALBEDO = mix(grass, blanket, on);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
