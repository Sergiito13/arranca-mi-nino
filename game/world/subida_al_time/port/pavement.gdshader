shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;

// UV in physical metres. UV2 contains the half-width of the through
// carriageway and the paint profile. Parking never shifts the centre line.
uniform float stop_m;
uniform float quay_m;
float band(float d,float radius,float aa) {
	return 1.0-smoothstep(radius-aa,radius+aa,abs(d));
}
float speckle(vec2 p) {
	vec3 v=fract(p.xyx*vec3(0.117,0.109,0.121));
	v+=dot(v,v.yxz+19.8);
	return fract((v.x+v.y)*v.z)-0.5;
}
void fragment(){
	float s=UV.x;
	float x=UV.y;
	float w=UV2.x;
	float t=abs(x);
	float edge=t-w;
	int mode=int(UV2.y+0.5);
	float a=clamp(fwidth(x)*0.6,0.002,0.12);
	float b=clamp(fwidth(s)*0.6,0.002,0.8);
	float dash=band(mod(s+1.0,7.5)-1.0,1.0,b);
	float white=0.0;
	float through=band(edge+0.15,0.068,a)*(1.0-smoothstep(0.70,0.92,COLOR.r));
	if (mode==3 || mode==4) {
		if(x>0.0 && ((s>1208.0 && s<1715.0) || (s>1805.0 && s<1823.0))) {
			through*=band(mod(s,2.0)-0.5,0.48,b);
			if(edge>0.0) { through=max(through,band(mod(s,5.5)-2.75,0.05,b)); }
		}
		float zebra=min(abs(s-1531.0),min(abs(s-1354.6),abs(s-stop_m-51.0)));
		float axis=mode==3 ? band(t,0.054,a)*dash : 0.0;
		if(zebra<10.0 && mode==3) { axis=band(t,0.054,a); }
		if(zebra<2.0 && mode==3 && t<w-0.28) {
			axis=band(mod(x+0.5,1.0)-0.5,0.245,a);
		}
		if (abs(s-stop_m)<4.3 || abs(s-quay_m)<5.0) { axis=0.0; through=0.0; }
		if (mode==4) {
			axis=max(axis,band(s-stop_m+4.95,0.20,b));
			// The single lane into the LP-2 and the forward arrow on 19.
			float tip=stop_m-10.1-s;
			if(tip>0.0 && tip<5.0) {
				float radius=tip<2.0 ? tip*0.305 : 0.075;
				axis=max(axis,band(t,radius,a));
			}
		}
		white=max(through,axis)*(1.0-COLOR.g);
	} else if (mode==1) {
		white=max(through,band(t,0.052,a)*dash);
	} else if(mode==2 || mode==6) {
		white=through;
	} else if(mode==5) {
		white=band(s-5.9,0.20,b)*band(mod(x,1.2)-0.6,0.40,a);
		if (s>2.35 && s<5.2) {
			white=max(white,max(band(t-(s-2.35)*0.191,0.074,a),band(s-5.1,0.09,b)*band(t,0.54,a)));
		}
	}
	float gravel=speckle(floor(UV*vec2(28.0,32.0)))*(1.0-smoothstep(0.02,0.09,max(a,b)));
	float wear=band(abs(t-0.5*w)-0.72,0.14,0.14);
	vec3 asphalt=mix(vec3(0.108,0.123,0.148),vec3(0.165,0.161,0.155),smoothstep(-0.48,0.25,edge));
	ALBEDO=mix(asphalt*(1.0+0.24*gravel-0.085*wear),vec3(0.89,0.88,0.83),white);
	ROUGHNESS=0.94;
}
