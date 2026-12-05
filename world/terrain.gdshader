shader_type spatial;
render_mode cull_back;
// Grey-box terrain coloured by vertex colour, with the fire grid painted
// on top: burning cells glow, burned cells are charred, wet cells darken.
// The fire texture holds one texel per fire cell:
//   R burning, G burned, B wetness (0..1).

uniform sampler2D fire_tex : filter_linear, repeat_disable, hint_default_black;
uniform float map_size = 2000.0;

varying vec3 world_pos;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = srgb_to_linear(COLOR.rgb);
	vec2 uv = (world_pos.xz + map_size * 0.5) / map_size;
	vec4 f = texture(fire_tex, uv);
	base = mix(base, vec3(0.025, 0.022, 0.02), clamp(f.g, 0.0, 1.0) * 0.92);
	base = mix(base, vec3(0.05, 0.09, 0.16), clamp(f.b, 0.0, 1.0) * 0.9);
	float flicker = 0.7 + 0.3 * sin(TIME * 9.0 + world_pos.x * 0.37 + world_pos.z * 0.23);
	ALBEDO = mix(base, vec3(0.95, 0.32, 0.04), clamp(f.r, 0.0, 1.0) * 0.85);
	EMISSION = vec3(1.0, 0.3, 0.03) * clamp(f.r, 0.0, 1.0) * 2.2 * flicker;
	ROUGHNESS = 1.0;
}
