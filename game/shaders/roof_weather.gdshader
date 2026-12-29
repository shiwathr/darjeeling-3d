shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float base_roughness : hint_range(0.05, 1.0) = 0.55;
uniform float base_metallic : hint_range(0.0, 1.0) = 0.45;
uniform float uv_scale = 1.0;

uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float wind_strength : hint_range(0.0, 2.0) = 0.3;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 tex_col = texture(albedo_tex, uv).rgb * tint_color.rgb;
	vec3 nrm_sample = texture(normal_tex, uv).rgb;

	// Slope factor: 1.0 = flat roof, 0.0 = vertical wall
	float flatness = clamp(v_world_nrm.y, 0.0, 1.0);
	float slope = clamp(1.0 - flatness, 0.0, 1.0);

	// Rainwater down-slope flow streaks
	float flow_speed = 1.2 + slope * 3.4 + wind_strength * 0.4;
	float streak_uv = uv.x * 14.0 + sin(uv.y * 6.0 + TIME * 1.5) * 0.25;
	float streak = smoothstep(0.58, 0.92, sin(streak_uv * 3.14159 + fract(uv.y * 2.5 - TIME * flow_speed) * 6.28318) * 0.5 + 0.5);
	float film = wetness * (0.45 + 0.55 * streak * rain_intensity);

	// Wet darkening + clearcoat specular film
	vec3 wet_col = tex_col * mix(1.0, 0.64, wetness);
	float rough = mix(base_roughness, 0.07, clamp(wetness + film * 0.4, 0.0, 1.0));
	float metal = mix(base_metallic, min(1.0, base_metallic + 0.12), wetness);

	// Geographically appropriate snow accumulation (sloped roofs shed snow faster)
	float snow_mask = clamp((snow_amount * 1.35 - (1.0 - flatness) * 0.72) * 2.2, 0.0, 1.0);
	snow_mask *= (1.0 - rain_intensity * 0.65);
	float snow_grain = hash21(floor(v_world_pos.xz * 8.0)) * 0.08;
	vec3 final_col = mix(wet_col, vec3(0.92, 0.95, 0.98) - snow_grain, snow_mask);
	rough = mix(rough, 0.78, snow_mask);
	metal = mix(metal, 0.0, snow_mask);

	ALBEDO = final_col;
	NORMAL_MAP = nrm_sample;
	NORMAL_MAP_DEPTH = mix(0.85, 0.45, snow_mask);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = mix(0.5, 0.85, wetness);
}
