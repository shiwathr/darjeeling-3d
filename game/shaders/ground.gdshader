shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// The hills: grass, with bare earth on steep banks and by the roads. Banks are painted from the side, so nothing looks stretched.
uniform sampler2D grass : repeat_enable, filter_linear_mipmap;
uniform sampler2D earth : repeat_enable, filter_linear_mipmap;
uniform float wet = 0.0;
varying vec3 at;
varying float flatness;

void vertex() {
	at = VERTEX;
	flatness = NORMAL.y;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2)); // The web renderer has already done this
#endif
}

void fragment() {
	// The same photo again, turned and much larger, hides the repeating
	vec3 patches = texture(grass, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * at.xz * 0.031).rgb;
	vec3 turf = texture(grass, at.xz * 0.36).rgb;
	vec3 soil = texture(earth, vec2(at.x + at.z, at.y * 1.2) * 0.42).rgb;
	float steep = 1.0 - smoothstep(0.60, 0.80, flatness + (patches.g - 0.7) * 0.5);
	float browner = smoothstep(0.0, 0.06, COLOR.r - COLOR.g);
	vec3 near = mix(turf, soil, max(steep, browner * 0.7));
	ALBEDO = COLOR.rgb * near * near * (0.25 + 1.04 * patches) * 1.25 * (1.0 - wet * 0.35);
	ROUGHNESS = 1.0;
}
