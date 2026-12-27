shader_type spatial;
render_mode diffuse_burley, specular_disabled;

varying vec3 world_position;
varying vec3 world_normal;
// Optional measured port road island, disabled for all ordinary tiles.
uniform int hatch_count = 0;
uniform vec2 hatch_outline[12];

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

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - a - d * clamp(dot(p-a,d)/max(dot(d,d), 0.0001),0.0,1.0));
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
	vec3 basalt = mix(vec3(0.125, 0.118, 0.17), vec3(0.54, 0.365, 0.258), 0.56 * ore + 0.44 * ledge);
	basalt *= (0.48 + 0.86 * facets + 0.33 * ledge);
	vec3 land = COLOR.rgb * (0.75 + 0.29 * mass + 0.19 * strata + 0.065 * facets);
	// The rock cutting beside the starting lay-by is dark basalt in A282-A290.
	// Fade within the measured local strip; all terrain outside stays unchanged.
	float start_cut=smoothstep(355.0,375.0,p.x)*(1.0-smoothstep(454.0,470.0,p.x))*smoothstep(86.0,100.0,p.z)*(1.0-smoothstep(177.0,195.0,p.z))*smoothstep(545.0,552.0,p.x+p.z);
	vec3 dark_basalt=mix(vec3(0.065,0.070,0.078),vec3(0.17,0.16,0.14),0.60*ore+0.40*facets);
	basalt=mix(basalt,dark_basalt,start_cut);
	ALBEDO = mix(land, basalt, rock * 0.87);
	if (hatch_count >= 3) {
		bool inside = false;
		float perimeter = 10000.0;
		for (int i=0; i<12; i++) {
			if (i>=hatch_count) { break; }
			vec2 a=hatch_outline[i]; vec2 b=hatch_outline[(i+1)%hatch_count];
			perimeter=min(perimeter,segment_distance(p.xz,a,b));
			if ((a.y>p.z)!=(b.y>p.z)) {
				float crossing=a.x+(b.x-a.x)*(p.z-a.y)/(b.y-a.y);
				if (p.x<crossing) { inside=!inside; }
			}
		}
		if (inside) {
			float aa=clamp(length(fwidth(p.xz))*0.6,0.005,0.20);
			float diagonal=abs(mod(dot(p.xz,vec2(0.55,0.835)),1.4)-0.7);
			float stripe=1.0-smoothstep(0.20-aa,0.20+aa,diagonal);
			float border=1.0-smoothstep(0.10-aa,0.10+aa,perimeter);
			ALBEDO=mix(vec3(0.108,0.123,0.148),vec3(0.89,0.88,0.83),max(stripe,border));
		}
	}

	// Vary the lighting of the cut faces without moving the collision surface.
	vec3 relief = VERTEX + NORMAL * (0.42 * strata + 0.115 * fissure);
	vec3 face = normalize(cross(dFdx(relief), dFdy(relief)));
	if (dot(face, NORMAL) < 0.0) {
		face = -face;
	}
	NORMAL = normalize(mix(NORMAL, face, 0.14 + 0.71 * rock));
	ROUGHNESS = 0.98;
}
