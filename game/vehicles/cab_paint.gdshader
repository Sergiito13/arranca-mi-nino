shader_type spatial;

// All wear stays attached to the sheet metal, including during body roll.
varying vec3 cab_position;
varying float side_fill;

float fleck(vec3 p) {
	vec3 cell = fract(p * vec3(0.113, 0.097, 0.127));
	cell += dot(cell, cell.yzx + vec3(19.73));
	return fract((cell.x + cell.y) * cell.z);
}

float mottling(vec3 p) {
	vec3 i = floor(p);
	vec3 f = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	float near_row = mix(mix(fleck(i), fleck(i+vec3(1,0,0)), f.x),
			mix(fleck(i+vec3(0,1,0)), fleck(i+vec3(1,1,0)), f.x), f.y);
	float far_row = mix(mix(fleck(i+vec3(0,0,1)), fleck(i+vec3(1,0,1)), f.x),
			mix(fleck(i+vec3(0,1,1)), fleck(i+vec3(1,1,1)), f.x), f.y);
	return mix(near_row, far_row, f.z);
}

void vertex() {
	cab_position = VERTEX;
	side_fill = abs(NORMAL.x);
}

void fragment() {
	vec3 p = cab_position;
	float arch_dist = abs(length(p.yz - vec2(0.395, -0.62)) - 0.46);
	float arch = (1.0 - smoothstep(0.0, 0.16, arch_dist)) * smoothstep(0.68, 0.83, abs(p.x));
	float sill = 1.0 - smoothstep(0.35, 0.47, p.y);
	float crease = 1.0 - smoothstep(0.0, 0.035, abs(p.y-0.583));
	float low = 1.0 - smoothstep(0.42, 1.10, p.y);
	float exposed = max(arch, max(sill, crease)) * (1.0 - smoothstep(0.85, 1.12, p.y));
	float dust = mottling(p * vec3(5.5, 11.0, 5.5));
	float grain = mottling(p * 88.0);
	float marks = mottling(p * vec3(166.0, 212.0, 166.0));
	// Resolve small flecks only when the projected surface supports them.
	float resolution = 1.0 - smoothstep(0.005, 0.017, length(fwidth(p)));
	float specks = smoothstep(0.68, 0.87, marks * 0.73 + grain * 0.27);
	float stain = (low * 0.11 + exposed * 0.12) * (dust + 0.18);
	float mud = mottling(p * vec3(9.0, 3.0, 7.0));
	stain += low * low * 0.10 * smoothstep(0.30, 0.78, mud);
	stain += resolution * ((0.19*low + 0.16*exposed)*specks + 0.030*grain*low);
	vec3 finish = mix(COLOR.rgb, vec3(0.34, 0.29, 0.25), clamp(stain, 0.0, 0.8));
	ALBEDO = finish * vec3(0.54, 0.55, 0.57);
	EMISSION = finish * (vec3(0.41, 0.40, 0.39) + 0.18 * side_fill);
	ROUGHNESS = 0.56 + 0.32*stain;
	SPECULAR = 0.18;
}
