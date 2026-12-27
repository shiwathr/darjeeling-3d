shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// The hills. Steep banks are painted from the side, so nothing looks stretched.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
uniform float wet = 0.0;
varying vec3 at;
varying float flatness;

void vertex() {
	at = VERTEX;
	flatness = NORMAL.y;
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	float steep = 1.0 - smoothstep(0.62, 0.80, flatness);
	vec3 near_top = texture(detail, at.xz * 0.17).rgb;
	vec3 near_side = texture(detail, vec2(at.x + at.z, at.y * 1.3) * 0.13).rgb;
	float broad = texture(detail, at.xz * 0.021).g;
	vec3 grain = mix(near_top, near_side, steep) * (0.55 + 0.6 * broad);
	ALBEDO = COLOR.rgb * mix(grain, grain * grain * 1.5, 0.35) * 1.75 * (1.0 - wet * 0.35);
	ROUGHNESS = 1.0;
}
