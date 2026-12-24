shader_type spatial;
render_mode diffuse_burley, specular_disabled;

varying vec3 world_position;
varying vec3 world_normal;

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Interpolate over the four corners of a tetrahedron. Each face has a
// constant gradient, even on vertical cuts, with no projection seams.
float planes(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 order = step(f.yzx, f);
	vec3 first = min(order, 1.0 - order.zxy);
	vec3 second = max(order, 1.0 - order.zxy);
	float top = max(max(f.x, f.y), f.z);
	float base = min(min(f.x, f.y), f.z);
	float mid = f.x + f.y + f.z - top - base;
	return dot(vec4(hash31(i), hash31(i + first), hash31(i + second), hash31(i + 1.0)),
		vec4(1.0 - top, top - mid, mid - base, base));
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 p = world_position;
	float slope = 1.0 - abs(normalize(world_normal).y);
	// Broad outcrops, tilted lava beds, then small fractures. Cell sizes
	// are in game metres. The source elevation and verge tints remain in RGB.
	float mass = planes(p * vec3(0.042, 0.066, 0.042));
	vec3 beds = vec3(dot(p.xz, vec2(0.17, 0.12)),
		p.y * 0.40 + dot(p.xz, vec2(0.051, -0.084)), dot(p.xz, vec2(-0.15, 0.21)));
	float strata = planes(beds + mass * 2.8);
	float fissure = planes(p.zxy * vec3(0.55, 0.76, 1.08) + strata * 0.93);
	float rock = smoothstep(0.07, 0.31, slope + 0.17 * (mass - 0.5) + 0.09 * (strata - 0.5));
	float ore = smoothstep(0.37, 0.82, 0.57 * mass + 0.43 * strata);
	float facets = floor(clamp(0.54 * fissure + 0.46 * strata, 0.0, 0.999) * 6.0) * 0.2;
	float ledge = floor(clamp(strata * 0.71 + mass * 0.29, 0.0, 0.999) * 5.0) * 0.25;
	vec3 basalt = mix(vec3(0.149, 0.115, 0.156), vec3(0.448, 0.293, 0.253), 0.56 * ore + 0.44 * ledge);
	basalt *= (0.69 + 0.49 * facets + 0.27 * ledge);
	vec3 land = COLOR.rgb * (0.8 + 0.26 * mass + 0.136 * strata + 0.043 * facets);
	ALBEDO = mix(land, basalt, rock * 0.87);

	// Vary the lighting of the cut faces without moving the collision surface.
	vec3 relief = VERTEX + NORMAL * (0.42 * strata + 0.115 * fissure);
	vec3 face = normalize(cross(dFdx(relief), dFdy(relief)));
	if (dot(face, NORMAL) < 0.0) {
		face = -face;
	}
	NORMAL = normalize(mix(NORMAL, face, 0.08 + 0.64 * rock));
	ROUGHNESS = 0.98;
}
