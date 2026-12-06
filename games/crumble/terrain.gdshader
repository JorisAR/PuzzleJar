shader_type canvas_item;
// Crisp, crumbly terrain from a coarse distance bitmap (see field.gd).
// R = signed depth, G = material id, B = scorch.

uniform vec4 shade : source_color = vec4(0.16, 0.12, 0.26, 1.0); // colour of the extruded side

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float depth_of(float r) {
	return (r * 255.0 - 128.0) / 4.5;
}

vec3 material(int m, vec2 p, float n) {
	if (m == 0) { // dirt
		vec3 c = mix(vec3(0.72, 0.50, 0.34), vec3(0.62, 0.42, 0.29), n);
		float peb = step(0.80, vnoise(p * 0.11 + 7.0));
		return mix(c, vec3(0.80, 0.60, 0.43), peb * 0.6);
	}
	if (m == 1) { // planks
		float row = floor(p.y / 22.0);
		float line = smoothstep(0.0, 2.5, abs(mod(p.y, 22.0) - 1.0)) ;
		float butt = smoothstep(0.0, 2.5, abs(mod(p.x + hash(vec2(row, 3.0)) * 130.0, 130.0) - 1.0));
		vec3 c = mix(vec3(0.89, 0.67, 0.42), vec3(0.80, 0.57, 0.34), hash(vec2(row, 1.0)));
		c *= 0.94 + 0.1 * vnoise(vec2(p.x * 0.02, p.y * 0.5));
		return c * mix(0.72, 1.0, line * butt);
	}
	if (m == 2) { // stone blocks
		float row = floor(p.y / 30.0);
		vec2 q = vec2(mod(p.x + mod(row, 2.0) * 32.0, 64.0), mod(p.y, 30.0));
		float seam = smoothstep(0.0, 3.0, min(min(q.x, 64.0 - q.x), min(q.y, 30.0 - q.y)));
		vec3 c = mix(vec3(0.62, 0.60, 0.74), vec3(0.54, 0.52, 0.67), hash(vec2(row, floor((p.x + mod(row, 2.0) * 32.0) / 64.0))));
		c *= 0.95 + 0.1 * n;
		return c * mix(0.78, 1.0, seam);
	}
	if (m == 3) { // ice
		float streak = smoothstep(0.55, 0.75, vnoise(vec2((p.x + p.y) * 0.035, (p.x - p.y) * 0.006)));
		return mix(vec3(0.66, 0.88, 0.98), vec3(0.90, 0.98, 1.0), streak);
	}
	if (m == 4) { // gum
		return mix(vec3(1.0, 0.58, 0.78), vec3(1.0, 0.70, 0.86), n);
	}
	// metal, never breaks
	float st = step(0.5, fract((p.x + p.y) / 36.0));
	return mix(vec3(0.33, 0.32, 0.44), vec3(0.38, 0.37, 0.50), st);
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 cell = UV * size;
	vec2 p = cell * 4.0;
	vec2 to_uv = TEXTURE_PIXEL_SIZE / 4.0;
	vec4 t = texture(TEXTURE, UV);
	float n = vnoise(p * 0.07);
	float fine = vnoise(p * 0.22) * 0.65 + vnoise(p * 0.55) * 0.35;
	float s = depth_of(t.r);
	float bite = min(0.0, fine - 0.55) * 6.0; // only ever nibbles, so nothing phantom appears
	float sn = s + bite;
	float soft = max(fwidth(p.x), 0.5) * 0.9;
	float a = smoothstep(-soft, soft, sn);

	ivec2 pick = clamp(ivec2(cell + (vec2(vnoise(p * 0.3), vnoise(p * 0.3 + 40.0)) - 0.5) * 0.8), ivec2(0), ivec2(size) - 1);
	int m = int(texelFetch(TEXTURE, pick, 0).g * 255.0 + 0.5);
	vec3 c = material(m, p, n);

	// light from above: bright lip on top edges, shade under ledges
	float up = depth_of(texture(TEXTURE, UV - vec2(0.0, 7.0) * to_uv).r);
	float down = depth_of(texture(TEXTURE, UV + vec2(0.0, 7.0) * to_uv).r);
	float near = 1.0 - smoothstep(2.0, 12.0, s);
	c += near * clamp((s - up) / 7.0, 0.0, 1.0) * vec3(0.20, 0.19, 0.16);
	c *= 1.0 - near * clamp((s - down) / 7.0, 0.0, 1.0) * 0.28;
	c *= mix(1.04, 0.84, smoothstep(0.0, 28.0, s));
	float burn = t.b * (1.0 - smoothstep(4.0, 22.0, s)) * (0.65 + 0.35 * fine);
	c = mix(c, vec3(0.17, 0.13, 0.18), burn * 0.85);

	// extruded side, drawn where the terrain just above reaches down behind us
	float back = 0.0;
	for (int i = 1; i <= 3; i++) {
		float d = depth_of(texture(TEXTURE, UV - vec2(0.0, float(i) * 4.5) * to_uv).r) + bite;
		back = max(back, smoothstep(-soft, soft, d));
	}
	vec3 side = mix(c * 0.45, shade.rgb, 0.55);
	COLOR = vec4(mix(side, c, a), max(a, back));
}
