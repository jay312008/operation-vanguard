shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_diff : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_diff : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_diff : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_diff : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_nor : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float tile_scale = 0.14;
uniform vec3 grass_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 dirt_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 rock_tint : source_color = vec3(1.0, 1.0, 1.0);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = v_world_pos.xz * tile_scale;
	vec2 uv_macro = v_world_pos.xz * (tile_scale * 0.18);

	// Blend weights encoded in vertex COLOR: R=road, G=grass, B=rock, remaining=dirt
	float w_road = COLOR.r;
	float w_grass = COLOR.g;
	float w_rock = COLOR.b;
	float w_dirt = max(0.0, 1.0 - w_road - w_grass - w_rock);
	float w_sum = max(0.001, w_road + w_grass + w_rock + w_dirt);
	w_road /= w_sum;
	w_grass /= w_sum;
	w_rock /= w_sum;
	w_dirt /= w_sum;

	vec3 c_grass = texture(grass_diff, uv).rgb * grass_tint;
	vec3 c_dirt = texture(dirt_diff, uv).rgb * dirt_tint;
	vec3 c_rock = texture(rock_diff, uv * 0.65).rgb * rock_tint;
	vec3 c_road = texture(road_diff, uv * 1.15).rgb;

	// Macro variation breaks up tiling across 360m terrain
	float macro = 0.86 + 0.28 * sin(uv_macro.x * 3.1 + sin(uv_macro.y * 2.3)) * cos(uv_macro.y * 2.7);
	vec3 col = (c_grass * w_grass + c_dirt * w_dirt + c_rock * w_rock + c_road * w_road) * macro;

	vec3 n_grass = texture(grass_nor, uv).rgb;
	vec3 n_dirt = texture(dirt_nor, uv).rgb;
	vec3 n_rock = texture(rock_nor, uv * 0.65).rgb;
	vec3 n_road = texture(road_nor, uv * 1.15).rgb;
	vec3 nrm = normalize(n_grass * w_grass + n_dirt * w_dirt + n_rock * w_rock + n_road * w_road);

	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.85;
	ROUGHNESS = mix(0.88, 0.78, w_road);
	METALLIC = 0.0;
}
