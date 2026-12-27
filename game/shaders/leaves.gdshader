shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
// Trees and bushes. Their tops move a little in the wind.
uniform float sway = 0.05;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float t = TIME * 1.1 + root.x * 0.13 + root.z * 0.17;
	float give = VERTEX.y * VERTEX.y * 0.012 * sway;
	VERTEX.x += (sin(t) + 0.4 * sin(t * 2.7)) * give;
	VERTEX.z += cos(t * 0.8) * give;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2)); // The web renderer has already done this
#endif
}

void fragment() {
	ALBEDO = COLOR.rgb * 0.7;
	ROUGHNESS = 1.0;
}
