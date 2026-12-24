shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
varying vec3 world;
varying vec3 direction;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	direction = abs(MODEL_NORMAL_MATRIX * NORMAL);
}
vec2 seed(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(0.1031,0.11369,0.13787));
	q += dot(q,q.yzx+19.19);
	return fract((q.xx+q.yz)*q.zy);
}
void fragment() {
	vec2 uv = vec2(direction.x>direction.z?world.z:world.x,world.y)*vec2(2.15,3.8);
	vec2 f = fract(uv);
	vec2 cell = floor(uv);
	float d0 = 5.0;
	float d1 = 5.0;
	float tone = 0.0;
	for(int i=-1;i<=1;i++) {
		for(int j=-1;j<=1;j++) {
			vec2 off = vec2(float(i),float(j));
			vec2 rng = seed(cell+off);
			vec2 delta = off+0.15+0.70*rng-f;
			float d = dot(delta,delta);
			if (d<d0) {
				d1 = d0;
				d0 = d;
				tone = rng.x;
			} else {
				d1 = min(d1,d);
			}
		}
	}
	float pixel = min(0.18,length(fwidth(uv)));
	float mortar = smoothstep(0.018-pixel,0.086+pixel,d1-d0);
	vec3 rock = mix(vec3(0.09,0.078,0.086),vec3(0.365,0.286,0.237),tone);
	ALBEDO = mix(vec3(0.085,0.068,0.065),rock,mortar) * COLOR.r;
	ROUGHNESS = 0.99;
}
