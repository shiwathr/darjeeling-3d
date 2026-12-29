shader_type sky;
// Sky over Darjeeling: colour, sun, soft cloud, stars and the snow range in the north (-Z).
// Nothing moves, so Godot works out the light from the sky only once each time the weather changes.
uniform vec3 top_color : source_color = vec3(0.2, 0.4, 0.72);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.8, 0.87);
uniform vec3 ground_color : source_color = vec3(0.3, 0.34, 0.32);
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.6, 0.65, 0.72);
uniform vec3 snow_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 snow_shade : source_color = vec3(0.55, 0.65, 0.8);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float cloud_amount = 0.8;
uniform float mountain_haze = 0.35;
uniform float sun_glow = 1.0;
uniform float stars = 0.0;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform sampler2D snow_range : repeat_disable, filter_linear;

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon_color, top_color, pow(clamp(up * 1.5, 0.0, 1.0), 0.55));
	if (d.y < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-d.y * 5.0, 0.0, 1.0));
	}
	if (stars > 0.0 && d.y > 0.02) {
		vec3 cell = floor(d * 190.0);
		float r = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		vec3 in_cell = fract(d * 190.0) - 0.5;
		col += vec3(smoothstep(0.9975, 1.0, r) * smoothstep(0.45, 0.1, length(in_cell)) * stars * smoothstep(0.02, 0.3, d.y));
	}
	float to_sun = LIGHT0_ENABLED ? max(dot(d, LIGHT0_DIRECTION), 0.0) : 0.0;
	// Atmospheric Mie + Rayleigh sun halo
	float mie = pow(to_sun, 6.0) * 0.14 + pow(to_sun, 32.0) * 0.16 + pow(to_sun, 120.0) * 0.28;
	col += sun_color * sun_glow * mie;
	if (!AT_CUBEMAP_PASS) {
		col += sun_color * sun_glow * smoothstep(0.99955, 0.99982, to_sun) * 4.5;
	}
	if (d.y > 0.015) {
		vec2 wind_base = vec2(TIME * 0.0011, TIME * 0.00035);
		vec2 uv = d.xz / (d.y + 0.16) * 0.21 + wind_base;
		vec2 c = textureLod(clouds, uv, up > 0.12 ? 0.0 : 1.5).rg;
		vec2 uv_hi = d.xz / (d.y + 0.26) * 0.44 - wind_base * 0.55;
		vec2 c_hi = textureLod(clouds, uv_hi, 1.0).rg;
		float cover = clamp(c.r * cloud_amount * smoothstep(0.015, 0.22, d.y) + c_hi.r * cloud_amount * 0.24 * smoothstep(0.04, 0.30, d.y), 0.0, 0.95);
		float silver = pow(to_sun, 10.0) * (1.0 - c.r * 0.45) * 0.42;
		vec3 lit = mix(cloud_shade, cloud_color, clamp(c.g * 0.85 + c_hi.g * 0.15, 0.0, 1.0)) + sun_color * sun_glow * silver;
		col = mix(col, lit, cover);
	}
	// The range spans 120 degrees, and the picture ends at a slope of 0.17: drawn half as high again as in life, as they feel
	float az = atan(d.x, -d.z);
	float rise = d.y / max(length(d.xz), 0.001);
	if (abs(az) < 1.047 && rise > -0.02 && rise < 0.169) {
		vec3 m = textureLod(snow_range, vec2(az / 2.0944 + 0.5, 1.0 - max(rise, 0.002) / 0.17), 0.0).rgb;
		vec3 snow = mix(snow_shade, snow_lit, m.r);
		vec3 rock = snow_shade * (0.45 + 0.35 * m.r);
		vec3 hill = mix(rock, snow, m.g);
		float low = 1.0 - smoothstep(0.0, 0.10, rise);
		col = mix(col, mix(hill, horizon_color, clamp(mountain_haze + low * 0.55, 0.0, 1.0)), smoothstep(0.35, 0.65, m.b) * smoothstep(1.047, 0.85, abs(az)));
	}
	COLOR = col;
}
