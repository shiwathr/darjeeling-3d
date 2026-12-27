shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Someone walking in the crowd. The steps follow the ground they cover, so they stand still when they stop.

void vertex() {
	if (UV.x != 0.0) {
		vec3 ahead = normalize(MODEL_MATRIX[2].xyz);
		float a = sin(dot(MODEL_MATRIX[3].xyz, ahead) * 4.4) * 0.45 * UV.x;
		vec2 p = vec2(VERTEX.y - UV.y, VERTEX.z);
		VERTEX.y = UV.y + p.x * cos(a) - p.y * sin(a);
		VERTEX.z = p.x * sin(a) + p.y * cos(a);
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2)); // The web renderer has already done this
#endif
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
