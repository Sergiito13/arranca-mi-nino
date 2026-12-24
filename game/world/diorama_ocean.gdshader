shader_type spatial;
render_mode unshaded, fog_disabled;

varying vec3 sea_position;

void vertex() {
	sea_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Orient broken streaks across the reflection of DrivingSession/Sun.
	// Use a horizontal basis to avoid an unstable glint near the horizon.
	vec2 sun_dir = vec2(0.857167, -0.515038);
	vec2 p = vec2(dot(sea_position.xz, sun_dir), dot(sea_position.xz, vec2(-sun_dir.y, sun_dir.x)));
	vec3 ray = sea_position - CAMERA_POSITION_WORLD;
	float range_m = max(length(ray.xz), 1.0);
	float alignment = clamp(dot(ray.xz / range_m, sun_dir), 0.0, 1.0);
	float reflection = pow(alignment, 46.0);
	float swell = sin(p.x * 0.065 + p.y * 0.029 + TIME * 0.42);
	float chop = cos(p.x * 0.113 - p.y * 0.15 - TIME * 0.36);
	float phase = p.x * 0.67 + 2.0 * swell + 1.6 * chop + TIME * 0.78;
	// Fade unresolved wavelets before the crest pattern starts shimmering.
	float resolved = 1.0 - smoothstep(0.5, 2.4, fwidth(phase));
	float crests = smoothstep(0.88, 0.99, sin(phase)) * smoothstep(-0.1, 0.62, chop + swell);
	float sparkle = mix(0.055, crests, resolved);

	// Preserve the mesh's shallow-water tint, but keep the open sea blue.
	vec3 water = COLOR.rgb * vec3(0.33, 0.70, 0.99);
	water *= 0.92 + 0.065 * swell + 0.04 * chop;
	water += vec3(0.19, 0.28, 0.29) * sparkle;
	water += vec3(0.88, 0.51, 0.14) * reflection * (0.17 + 0.83 * sparkle);
	// Limit haze over water so distant waves don't turn into a grey sheet.
	float haze = smoothstep(300.0, 3600.0, range_m);
	vec3 horizon = mix(vec3(0.37, 0.57, 0.78), vec3(0.97, 0.57, 0.31), pow(alignment, 7.0));
	ALBEDO = mix(water, horizon, haze * 0.59);
}
