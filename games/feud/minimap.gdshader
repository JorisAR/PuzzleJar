shader_type canvas_item;
// The terrain bitmap (see crumble/field.gd) as a flat little map.

uniform float lava = 0.9;         // v coordinate of the lava surface
uniform vec4 sky : source_color = vec4(0.3, 0.25, 0.5, 1.0);

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	int m = int(texelFetch(TEXTURE, ivec2(UV / TEXTURE_PIXEL_SIZE), 0).g * 255.0 + 0.5);
	vec3 c = vec3(0.72, 0.50, 0.34);
	if (m == 1) c = vec3(0.89, 0.67, 0.42);
	if (m == 2) c = vec3(0.60, 0.58, 0.72);
	if (m == 3) c = vec3(0.72, 0.90, 0.98);
	if (m == 4) c = vec3(1.0, 0.62, 0.80);
	if (m == 5) c = vec3(0.36, 0.35, 0.47);
	vec3 bg = UV.y > lava ? vec3(1.0, 0.48, 0.24) : sky.rgb;
	COLOR = vec4(mix(bg, c, smoothstep(0.47, 0.53, t.r)), 1.0);
}
