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
// Local lettering in metres, read along increasing chainage. The short
// strokes stay in the asphalt shader, without floating paint polygons.
float stroke_box(vec2 p,vec2 size,float aa) {
	vec2 edge=abs(p)-size;
	return 1.0-smoothstep(-aa,aa,max(edge.x,edge.y));
}
float stencil(vec2 p,int glyph,float aa) {
	float x=p.x;
	float y=p.y;
	float h=stroke_box(vec2(x,abs(y)-0.73),vec2(0.19,0.065),aa);
	float m=stroke_box(p,vec2(0.19,0.064),aa);
	if (glyph==0) { // S
		return max(max(h,m),stroke_box(vec2(x+0.15*sign(y),y),vec2(0.055,0.73),aa));
	}
	if (glyph==1) { // T
		return max(stroke_box(vec2(x,y-0.73),vec2(0.21,0.065),aa),stroke_box(p,vec2(0.055,0.78),aa));
	}
	if (glyph==2) { // O / 0
		return max(h,stroke_box(vec2(abs(x)-0.15,y),vec2(0.055,0.73),aa));
	}
	if (glyph==3) { // P
		float stem=stroke_box(vec2(x+0.15,y),vec2(0.055,0.79),aa);
		float bowl=stroke_box(vec2(x-0.15,y-0.36),vec2(0.055,0.37),aa);
		return max(stem,max(bowl,max(m,y>0.0?h:0.0)));
	}
	return max(max(h,m),stroke_box(vec2(x-0.15,y),vec2(0.055,0.73),aa)); // 3
}
float arrow(float x,float tip,float aa) {
	return tip>0.0 && tip<5.0 ? band(x,tip<2.0 ? tip*0.305 : 0.075,aa) : 0.0;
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
		bool angled=(s>1770.0 && s<1820.0) || (s>2000.0 && s<2101.0);
		if(COLOR.b>0.5 && ((x<0.0)==(s>2000.0))) {
			through*=band(mod(s,2.0)-0.5,0.48,b);
			if(edge>0.0) {
				float slot=angled ? s-edge : s;
				float pitch=angled ? 3.4 : 5.5;
				through=max(through,band(mod(slot,pitch)-pitch*0.5,0.05,b));
			}
		}
		// OSM 2563744259, 2093767234 and 702773653. The stripes near
		// 1531 cross the side entrance only. Do not mark the main road there.
		float cross_s=s<1580.0?1354.636:(s<1950.0?1799.847:2103.288);
		float rel=s-cross_s;
		float axis=mode==3 ? band(t,0.054,a)*dash : 0.0;
		if (s>1677.0 && s<1692.0) { axis=band(t,0.054,a); }
		if (abs(rel)<7.0) {
			float stop_line=band(rel+sign(x)*4.65,0.20,b);
			axis=stop_line;
			if (abs(rel)<2.0) {
				float pitch=s<1580.0 ? w*0.25 : 1.0;
				axis=band(mod(x,pitch)-0.5*pitch,0.245,a);
				through=0.0;
			}
		}
		if (abs(s-stop_m)<4.3 || abs(s-quay_m)<5.0) { axis=0.0; through=0.0; }
		if (mode==4 && s<stop_m) {
			axis=max(axis,band(s-stop_m+4.95,0.20,b));
			float y=s-stop_m+8.0;
			if (abs(y)<1.0 && t<1.07) {
				int g=int(floor((x+1.07)/0.535));
				axis=max(axis,stencil(vec2(x-(float(g)-1.5)*0.535,y),g,max(a,b*0.45)));
			}
			axis=max(axis,arrow(x,stop_m-10.1-s,a));
		}
		if (mode==4 && s>quay_m) {
			axis=max(arrow(x,2158.0-s,a),arrow(x,2213.0-s,a));
			if(s>2208.0 && s<2212.0 && x<0.0) {
				axis=max(axis,band(s-2209.7+x,0.095,b)*band(x+0.42,0.47,a));
				axis=max(axis,stroke_box(vec2(x+0.76,s-2210.55),vec2(0.25,0.08),a));
				axis=max(axis,stroke_box(vec2(x+0.93,s-2210.38),vec2(0.08,0.25),a));
			}
			if(abs(s-2200.0)<2.1) {
				vec2 p=vec2(x,(s-2200.0)*0.59);
				axis=max(axis,band(length(p)-0.98,0.064,max(a,0.6*b)));
				axis=max(axis,stencil(vec2((x+0.29)*1.25,p.y*1.23),4,a));
				axis=max(axis,stencil(vec2((x-0.29)*1.25,p.y*1.23),2,a));
			}
			if (s>2214.0 && s<2217.7) {
				axis=max(axis,band(t-(s-2214.0)*0.167,0.074,a));
				axis=max(axis,band(s-2217.5,0.09,b)*band(t,0.60,a));
			}
			axis=max(axis,band(s-2221.03,0.20,b)*band(mod(x,1.2)-0.6,0.40,a));
		}
		white=max(through,axis)*(1.0-COLOR.g);
	} else if (mode==7) {
		// QuayAccess. The crossing cuts obliquely across both lanes in pn13.
		float rel=s-43.333+0.58*x;
		white=max(through,band(t,0.052,a)*dash);
		if (abs(rel)<2.0) {
			white=band(mod(x-0.58*(s-43.333),1.16)-0.58,0.28,max(a,b*0.58));
		} else if (abs(s-43.333)<8.0) {
			white=max(through,band(s-43.333+sign(x)*6.9,0.20,b));
		}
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
	// A346: the narrow transverse drain precedes the split.
	if (mode==3 && abs(s-1689.0)<0.20) {
		asphalt=mix(vec3(0.048),vec3(0.24),band(mod(x,0.14)-0.07,0.025,a));
	}
	ALBEDO=mix(asphalt*(1.0+0.24*gravel-0.085*wear),vec3(0.89,0.88,0.83),white);
	ROUGHNESS=0.94;
}
