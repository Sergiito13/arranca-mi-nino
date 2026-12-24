shader_type sky;

// Afternoon sun. Its azimuth also sets the glints in diorama_ocean.
const vec3 SUN_DIR = vec3(0.684563, 0.601815, -0.411334);

float hash21(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

// A rounded lobe, with an approximate signed distance and two coordinates
// of its normal. Keep the front lobe at overlaps to give a layered edge.
vec3 lobe(vec2 p, float radius) {
	return vec3((radius * radius - dot(p, p)) / radius, p / radius);
}

vec3 nearer_lobe(vec3 a, vec3 b) {
	return a.x > b.x ? a : b;
}

vec3 cumulus(vec3 sky_color, vec2 ray, float count, float base, float spread, float sunlight, float toward_sun) {
	// In integer sectors the view wraps exactly at the seam. Leave a small
	// interval at either end of each sector for uninterrupted blue.
	float sector = fract(ray.x) * count;
	float id = floor(sector);
	float seed = hash21(vec2(id, count));
	float width = 0.31 + 0.33 * hash21(vec2(count, id + 2.0));
	float offset_x = 0.5 + (0.5 - width * 0.45) * (seed * 2.0 - 1.0);
	vec2 p = vec2((fract(sector) - offset_x) / width,
		(ray.y - base - seed * 0.092) * count / (6.2831853 * spread));
	float peak = 0.13 + 0.078 * seed;
	vec3 face = lobe(p - vec2(0.11 - 0.21 * seed, peak - 0.067), peak);
	face = nearer_lobe(face, lobe(p - vec2(-0.19, 0.054), 0.12 + 0.040 * width));
	face = nearer_lobe(face, lobe(p - vec2(0.184, 0.051), 0.15 - 0.052 * seed));
	face = nearer_lobe(face, lobe(p - vec2(-0.33, 0.014), 0.076));
	face = nearer_lobe(face, lobe(p - vec2(0.325, 0.006), 0.096));
	face = nearer_lobe(face, lobe(p * vec2(0.28, 1.0), 0.108));

	float cover = smoothstep(-0.006, 0.006, face.x) * smoothstep(-0.09, -0.065, p.y);
	float lightness = 0.35 + 0.38 * face.z + 0.39 * face.y * sunlight + 1.15 * p.y;
	float bands = floor(clamp(lightness, 0.0, 0.999) * 5.0) * 0.25;
	vec3 shade = vec3(0.818, 0.681, 0.904);
	vec3 cream = mix(vec3(1.0, 0.932, 0.805), vec3(1.0, 0.904, 0.72), toward_sun);
	vec3 cloud = mix(shade, cream, mix(bands, clamp(lightness, 0.0, 1.0), 0.65));
	float rim = (1.0 - smoothstep(0.0, 0.033, face.x)) * smoothstep(0.29, 0.7, lightness);
	return mix(sky_color, mix(cloud, cream, rim), cover);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(0.0, d.y);
	float sun = clamp(dot(d, SUN_DIR), 0.0, 1.0);
	float toward_sun = pow(sun, 4.0);
	vec3 horizon = mix(vec3(0.79, 0.794, 0.96), vec3(0.97, 0.81, 0.79), toward_sun);
	vec3 result = mix(horizon, vec3(0.245, 0.553, 1.0), smoothstep(0.0, 0.32, h));
	result = mix(result, vec3(0.053, 0.305, 0.815), smoothstep(0.25, 0.93, h));
	result += vec3(0.21, 0.12, 0.025) * pow(sun, 8.0);
	if (d.y > -0.02 && h < 0.34) {
		vec2 ray = vec2(atan(d.z, d.x) / 6.2831853, d.y);
		float side_light = dot(normalize(vec2(-d.z, d.x)), SUN_DIR.xz);
		result = cumulus(result, ray, 14.0, 0.02, 0.33, side_light, toward_sun);
		result = cumulus(result, ray + vec2(0.133, 0.0), 10.0, 0.137, 0.43, side_light, toward_sun);
	}
	result += vec3(0.63, 0.38, 0.13) * pow(sun, 79.0);
	result = mix(result, vec3(1.0, 0.99, 0.86), smoothstep(0.9991, 0.99935, sun));
	COLOR = mix(result, vec3(0.25, 0.465, 0.755), smoothstep(0.0, 0.14, -d.y));
}
