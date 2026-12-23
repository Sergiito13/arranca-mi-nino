shader_type sky;

// Keep the low western sun aligned with DrivingSession/Sun (-22, -111, 0)
// and the reflection on the Atlantic.
const vec3 SUN_DIR = vec3(-0.8656007, 0.3746066, -0.3322730);

float hash21(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + 1.0), f.x), f.y);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(0.0, d.y);
	float sun = clamp(dot(d, SUN_DIR), 0.0, 1.0);
	float west = pow(sun, 4.0);
	vec3 horizon = mix(vec3(0.87, 0.515, 0.36), vec3(1.0, 0.43, 0.13), west);
	vec3 sky_color = mix(horizon, vec3(0.087, 0.32, 0.63), smoothstep(0.0, 0.37, h));
	sky_color = mix(sky_color, vec3(0.025, 0.11, 0.37), smoothstep(0.31, 0.94, h));
	sky_color += vec3(0.62, 0.25, 0.06) * pow(sun, 15.0);

	// Intersect a cloud deck with the view ray. The continuous projection
	// avoids an azimuth seam when orbiting the vehicle through 360 degrees.
	vec2 p = d.xz * vec2(2.6, 3.2) / (h + 0.18) + vec2(5.2, 1.7);
	float bank = cloud_noise(p);
	vec2 q = vec2(p.x + p.y, p.x - p.y) * 1.74;
	float detail = cloud_noise(q);
	float mass = bank * 0.65 + detail * 0.25 + cloud_noise(p * 5.2) * 0.10;
	mass += 0.10 * (1.0 - smoothstep(0.05, 0.25, h));
	float cloud = smoothstep(0.54, 0.554, mass) * smoothstep(0.01, 0.07, h);
	float relief = mass - cloud_noise(p + SUN_DIR.xz * 0.32);
	float facet = floor(clamp(0.34 + 1.15 * relief + 0.36 * detail, 0.0, 0.999) * 5.0) * 0.25;
	vec3 shade = mix(vec3(0.48, 0.31, 0.55), vec3(0.78, 0.23, 0.17), west);
	vec3 lit = mix(vec3(1.0, 0.74, 0.54), vec3(1.0, 0.64, 0.24), west);
	vec3 cloud_color = mix(shade, lit, facet);
	float rim = (1.0 - smoothstep(0.54, 0.59, mass)) * (0.25 + 0.75 * west);
	cloud_color = mix(cloud_color, vec3(1.0, 0.75, 0.46), rim);

	vec3 result = mix(sky_color, cloud_color, cloud * 0.92);
	// A bright core and two falloffs keep the sunset readable through haze.
	result += vec3(0.61, 0.29, 0.054) * pow(sun, 100.0)
		+ vec3(0.36, 0.23, 0.08) * pow(sun, 430.0);
	result = mix(result, vec3(1.0, 0.95, 0.64), smoothstep(0.99855, 0.99885, sun));
	COLOR = mix(result, vec3(0.16, 0.32, 0.48), smoothstep(0.0, 0.18, -d.y));
}
