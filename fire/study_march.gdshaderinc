render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
#include "res://fire/march.gdshaderinc"
#include "res://fire/empty_space.gdshaderinc"

uniform sampler3D field : filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tile_size;
uniform vec3 inset;
uniform vec3 tile_a;
uniform vec3 tile_b;
uniform vec3 scale_a = vec3(1.0);
uniform vec3 scale_b = vec3(1.0);
uniform vec3 offset_a;
uniform vec3 offset_b;
uniform vec3 metric = vec3(1.0);
uniform vec2 shear;
uniform float phase;
uniform int budget = 48;
uniform int fuel;
uniform int form;
uniform float brightness = 1.0;
uniform float density = 1.0;
uniform float flame_k = 34.0;
uniform float soot_k = 3.0;
uniform float line_front = 1.12;
uniform vec3 cool;
uniform vec3 hot;
varying vec3 surface;
varying vec3 eye;

void vertex() {
	surface = VERTEX+0.5;
	eye = (inverse(MODELVIEW_MATRIX)*vec4(0.,0.,0.,1.)).xyz+0.5;
}

void fragment() {
	vec3 ray = normalize(surface-eye);
	vec3 inv_ray = 1.0/mix(vec3(0.000001),ray,greaterThan(abs(ray),vec3(0.000001)));
	vec3 lo = min(-eye*inv_ray,(1.0-eye)*inv_ray);
	float start = max(0.0,max(lo.x,max(lo.y,lo.z)));
	float end = length(surface-eye);
	float depth = textureLod(scene_depth,SCREEN_UV,0.0).r;
	vec4 opaque = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,depth,1.0);
	end = min(end,(opaque.z/opaque.w)*end/VERTEX.z);
	if (end<=start) { discard; }
	int steps = clamp(int(ceil((end-start)*float(budget))),3,budget);
	float ds = (end-start)/float(steps);
	float jitter = fract(52.9829189*fract(dot(FRAGCOORD.xy,vec2(0.06711056,0.00583715))));
	bool along_x = form==1 || form==3;
	vec3 pad = vec3(abs(shear.x),0.0,abs(shear.y));
	ivec2 span = sample_range(along_x ? eye.yxz : eye,along_x ? inv_ray.yxz : inv_ray,
		start,ds,jitter,steps,along_x ? pad.yxz : pad);
	if (span.x>=span.y) { discard; }
	float optical_step = ds*length(ray*metric)*density;
	float strides=steps_per_cell(ray,shear,ds);
#ifdef FIRELIGHT_TRIM_ENDS
	if (skip_voids) {
		vec3 first=eye+ray*(start+ds*(jitter+float(span.x)));
		first.xz-=shear*first.y*first.y;
		span.x+=clear_samples(first,strides);
		vec3 last=eye+ray*(start+ds*(jitter+float(span.y-1)));
		last.xz-=shear*last.y*last.y;
		span.y-=clear_samples(last,strides);
		if (span.x>=span.y) { discard; }
	}
#endif
	float trans = 1.0;
	vec3 radiance = vec3(0.0);
	for (int i=span.x; i<span.y; i++) {
		vec3 pos = eye+ray*(start+ds*(jitter+float(i)));
		vec3 uv = pos;
		uv.xz -= shear*pos.y*pos.y;
#ifdef FIRELIGHT_SKIP_INTERIOR
		if (skip_voids) {
			int advance=clear_samples(uv,strides);
			if (advance>0) { i+=advance-1; continue; }
		}
#endif
		vec3 u = clamp(uv*scale_a+offset_a,inset,1.0-inset);
		vec3 v = clamp(uv*scale_b+offset_b,inset,1.0-inset);
		vec2 field_value = mix(textureLod(field,tile_a+u*tile_size,0.0).rg,
			textureLod(field,tile_b+v*tile_size,0.0).rg,phase);
		vec2 physical = field_value*field_value;
		if (form==3) {
			physical *= 1.0-smoothstep(line_front-0.10,line_front,pos.x);
		}
		float h = physical.x;
		float progress = form==1 ? pos.x : pos.y;
		float fire = h*flame_k;
		float smoke = physical.y*soot_k;
		if (fire+smoke==0.0) { continue; }
		float temperature = smoothstep(0.090,0.75,h);
		vec3 flame_color = mix(cool,hot,vec3(temperature,temperature*temperature,temperature*temperature*temperature));
		if (fuel==2) {
			// Clean gas emits from a thin reaction sheet; leave its interior transparent.
			fire = flame_k*smoothstep(0.015,0.39,h)*(1.0-0.58*smoothstep(0.47,1.0,h));
			flame_color = mix(cool,hot,smoothstep(0.16,0.82,h));
		} else if (fuel==1) {
			fire *= (1.0-0.49*smoothstep(0.34,0.96,progress))/(1.0+4.5*physical.y);
		} else if (fuel==3) {
			fire *= smoothstep(0.045,0.34,h)/(1.0+1.7*physical.y);
		}
		float ext = fire+smoke;
		float loss = 1.0-exp(-ext*optical_step);
		// Cooler dense interiors receive less skylight; the leading skin catches light from below.
		float skylight = (0.31+0.69*pos.y)/(1.0+5.0*physical.y);
		vec3 soot_color = vec3(0.070,0.080,0.104)*skylight + vec3(0.23,0.047,0.009)*h*brightness;
		radiance += trans*loss*(fire*flame_color*brightness+smoke*soot_color)/max(0.00001,ext);
		trans *= 1.0-loss;
		if (trans<0.012) { break; }
	}
	ALPHA = 1.0-trans;
	ALBEDO = radiance/max(ALPHA,0.00001);
}
