shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_lambert_wrap, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 tint_a : source_color = vec3(0.92, 1.02, 0.82);
uniform vec3 tint_b : source_color = vec3(0.76, 0.86, 0.58);
uniform float wind_strength = 0.30;
uniform float wind_speed = 2.2;
uniform vec2 wind_dir = vec2(0.88, 0.47);

varying float v_patch;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flex = clamp(VERTEX.y * 1.6, 0.0, 1.2);
	float flex2 = flex * flex;
	float wave = sin(TIME * wind_speed + wp.x * 0.14 + wp.z * 0.11);
	float gust = sin(TIME * (wind_speed * 0.5) + wp.x * 0.045 - wp.z * 0.06) * 0.5 + 0.5;
	float flutter = sin(TIME * (wind_speed * 2.6) + wp.x * 1.2 + wp.z * 1.0) * 0.20;
	float disp = (wave * (0.65 + 0.6 * gust) + flutter) * wind_strength * flex2;
	VERTEX.x += wind_dir.x * disp;
	VERTEX.z += wind_dir.y * disp;
	VERTEX.y -= abs(disp) * 0.16;
	v_patch = 0.5 + 0.5 * sin(wp.x * 0.08 + cos(wp.z * 0.09) * 1.6);
	// Pure upward normal prevents dark back-face shadowing on crossed grass cards
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < 0.42) {
		discard;
	}
	vec3 patch_tint = mix(tint_a, tint_b, v_patch);
	float ao = mix(0.68, 1.12, clamp(UV.y, 0.0, 1.0));
	ALBEDO = tex.rgb * patch_tint * ao;
	BACKLIGHT = vec3(0.24, 0.32, 0.12);
	ROUGHNESS = 0.85;
	METALLIC = 0.0;
}
