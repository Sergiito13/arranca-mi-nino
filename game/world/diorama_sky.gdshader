shader_type sky;

// Analytic sky: warm horizon, Atlantic blue zenith and faceted cloud banks.
// No photographic texture or weather simulation.
float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float value_noise(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
		mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void sky() {
	vec3 d=normalize(EYEDIR);
	float h=max(d.y,0.0);
	vec3 sun_dir=normalize(vec3(-0.88,0.27,0.18));
	float s=dot(d,sun_dir);
	vec3 horizon=mix(vec3(0.57,0.68,0.80),vec3(0.98,0.47,0.22),0.35+0.65*pow(max(s,0.0),5.0));
	vec3 base=mix(horizon,vec3(0.22,0.44,0.70),smoothstep(0.0,0.36,h));
	base=mix(base,vec3(0.08,0.24,0.54),smoothstep(0.35,1.0,h));
	base+=vec3(0.46,0.22,0.065)*pow(max(s,0.0),28.0);
	float disk=smoothstep(0.9978,0.9988,s);
	base=mix(base,vec3(1.0,0.86,0.50),disk);
	// Project the cloud layer onto the sky hemisphere. A broad noise field
	// controls occupancy; discrete luminance bands give an illustrated edge.
	vec2 p=vec2(atan(d.z,d.x)*1.85,d.y*5.1)+vec2(1.43,2.1);
	vec2 cell=floor(p);
	vec2 local=fract(p);
	float density=0.0;
	for(int iy=-1;iy<=1;iy++){
		for(int ix=-1;ix<=1;ix++){
			vec2 off=vec2(float(ix),float(iy));
			vec2 c=cell+off;
			float rnd=hash21(c);
			vec2 center=off+vec2(0.22+0.55*rnd,0.24+0.52*hash21(c+7.13));
			vec2 q=(local-center)/vec2(0.77+rnd*0.24,0.35+hash21(c+1.4)*0.22);
			float outline=1.0-length(q);
			outline+=(value_noise(p*8.0)-0.5)*0.24;
			density=max(density,outline*smoothstep(0.36,0.74,rnd));
		}
	}
	float altitude=smoothstep(0.035,0.11,h)*(1.0-smoothstep(0.82,1.0,h));
	float cloud=smoothstep(0.015,0.14,density)*altitude;
	float facet=floor(clamp(density*1.6+value_noise(p*3.1)*0.35,0.0,0.999)*5.0)/4.0;
	vec3 shadow=mix(vec3(0.55,0.45,0.56),vec3(0.68,0.38,0.25),pow(max(s,0.0),3.0));
	vec3 lit=mix(vec3(0.92,0.85,0.80),vec3(1.0,0.68,0.43),pow(max(s,0.0),2.0));
	base=mix(base,mix(shadow,lit,facet),cloud*0.94);
	if(d.y<0.0) base=mix(horizon,vec3(0.15,0.22,0.29),smoothstep(0.0,0.16,-d.y));
	COLOR=base;
}
