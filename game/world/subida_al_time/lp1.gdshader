shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// UV is in metres (source chainage and actual signed lateral distance).
// The second channel carries local half-width and the centre paint mask.
float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float stripe(float d, float half_width, float aa) {
	return 1.0 - smoothstep(half_width-aa, half_width+aa, abs(d));
}

// A surveyed cement apron overlaps the pre-existing shoulder geometry.
// Colour only: no alteration of the measured lanes or collision height.
uniform int cement_count = 0;
uniform vec2 cement_outline[16];
varying vec2 world_plan;
void vertex() { world_plan = VERTEX.xz; }
bool in_cement(vec2 p) {
	bool inside = false;
	for (int i=0; i<16; i++) {
		if (i>=cement_count) { break; }
		vec2 a=cement_outline[i];
		vec2 b=cement_outline[(i+1)%cement_count];
		if ((a.y>p.y)!=(b.y>p.y)) {
			float x=a.x+(b.x-a.x)*(p.y-a.y)/(b.y-a.y);
			if (p.x<x) { inside=!inside; }
		}
	}
	return inside;
}
void fragment() {
	float t = abs(UV.y);
	float half_road = UV2.x;
	float edge = t - half_road;
	float tyre = abs(abs(t - half_road*0.5) - 0.70);
	float wear = 1.0 - smoothstep(0.05, 0.34, tyre);
	vec2 grain = UV * vec2(23.0, 33.0);
	float detail = 1.0 - smoothstep(0.5, 1.4, length(fwidth(grain)));
	float gravel = (hash(floor(grain))-0.5) * detail;
	float fade = smoothstep(-0.45,0.07,edge);
	vec3 asphalt = mix(vec3(0.108,0.123,0.148), vec3(0.163,0.166,0.165),fade);
	// Local bridge and junction approach. Match the parking and junction asphalt.
	float start_zone=1.0-smoothstep(95.0,120.0,UV.x);
	asphalt=mix(asphalt,vec3(0.18,0.205,0.235),start_zone);
	asphalt *= 1.0 - 0.095*wear + mix(0.26,0.11,start_zone)*gravel;
	float aa = clamp(fwidth(t)*0.61,0.002,0.080);
	float dash = stripe(mod(UV.x+1.6,8.0)-1.6,1.55,clamp(fwidth(UV.x),0.01,1.5));
	float white = max(stripe(edge+0.155,0.062,aa), stripe(t,0.055,aa)*max(dash,UV2.y));
	if (edge>0.04 && UV.x>6000.0 && in_cement(world_plan)) { asphalt=vec3(0.46,0.465,0.455)*(1.0+gravel*0.065); }
	ALBEDO = mix(asphalt,mix(vec3(0.87,0.862,0.81),vec3(0.76,0.76,0.73),start_zone)*(1.0+gravel*0.09),white);
	ROUGHNESS = 0.94;
}
