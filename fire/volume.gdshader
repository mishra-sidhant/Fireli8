shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
#include "res://fire/march.gdshaderinc"
#include "res://fire/empty_space.gdshaderinc"

uniform sampler3D plume : filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tile_a;
uniform vec3 tile_b;
uniform float phase;
uniform float strength = 1.0;
uniform vec2 wind;
uniform float roll;
uniform sampler3D turbulence : filter_linear, repeat_enable;
uniform int budget = 44;
varying vec3 surface;
varying vec3 eye;

void vertex() {
	surface = VERTEX + 0.5;
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0,0.0,0.0,1.0)).xyz + 0.5;
}

void fragment() {
	vec3 ray = normalize(surface-eye);
	vec3 safe_ray = mix(vec3(0.00001),ray,greaterThan(abs(ray),vec3(0.00001)));
	vec3 a = -eye / safe_ray;
	vec3 b = (vec3(1.0)-eye) / safe_ray;
	vec3 lo = min(a,b);
	float start = max(0.0,max(lo.x,max(lo.y,lo.z)));
	float end = length(surface-eye);
	float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 view_hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.0-1.0,z,1.0);
	end = min(end, (view_hit.z / view_hit.w) * end / VERTEX.z);
	if (end <= start) { discard; }

	// Aim for constant spacing through short chords. Samples never cross frame tiles.
	int steps = clamp(int(ceil((end-start)*float(budget))),3,budget);
	float ds = (end-start) / float(steps);
	float strides=steps_per_cell(ray,wind,ds);
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056,0.00583715))));
	ivec2 span = strength > 0.999 ? sample_range(eye,1.0/safe_ray,start,ds,jitter,steps,vec3(abs(wind.x),0.,abs(wind.y))) : ivec2(0,steps);
	if (span.x >= span.y) { discard; }
	vec3 accumulated = vec3(0.0);
	float trans = 1.0;
	const vec3 inset = 0.5/vec3(96.0,128.0,96.0);
	const vec3 tile_size = 1.0/vec3(4.0,4.0,6.0);
	for (int i=span.x; i<span.y; i++) {
		vec3 pos = eye+ray*(start+ds*(jitter+float(i)));
		vec3 uv = pos;
		uv.y /= mix(0.44,1.0,strength);
		uv.xz -= wind * uv.y*uv.y;
		if (skip_voids && strength==1.0 && max(abs(wind.x),abs(wind.y))<=1.0) {
			int advance=clear_samples(uv,strides);
			if (advance>0) { i+=advance-1; continue; }
		}
		vec3 curl = textureLod(turbulence,uv*vec3(1.5,2.0,1.5)-vec3(0.,roll,0.),0.0).rgb-0.5;
		uv += curl*vec3(0.038,0.024,0.038);
		vec3 rise = vec3(wind.x*0.002,0.011,wind.y*0.002)*smoothstep(0.04,0.45,uv.y);
		vec3 uv0 = clamp(uv-rise*phase,inset,1.0-inset);
		vec3 uv1 = clamp(uv+rise*(1.0-phase),inset,1.0-inset);
		float v0 = textureLod(plume,tile_a + uv0*tile_size,0.0).r;
		float v1 = textureLod(plume,tile_b + uv1*tile_size,0.0).r;
		const float neutral = 24.0/255.0;
		float code = mix(v0,v1,phase)-neutral;
		if (abs(code)<0.000001) { continue; }
		float reaction = max(0.0,code)/(1.0-neutral);
		float heat = reaction*reaction*max(0.55,1.0+0.58*curl.z);
		float fire_k = max(0.0,heat-0.014) * 35.0 * strength;
		float smoke_k = max(-code,0.0)/neutral * 0.52 * smoothstep(0.13,0.62,pos.y) * strength;
		float extinction = fire_k + smoke_k;
		float absorb = 1.0-exp(-extinction*ds);
		// Low reaction values radiate red; bright strands converge towards pale gold.
		float hot = smoothstep(0.09,0.455,heat);
		// Keep the thin, cooler reaction front distinct from the white-gold core.
		float root = (1.0-smoothstep(0.035,0.14,pos.y))*(1.0-hot);
		vec3 color = vec3(0.86+4.6*hot,0.12+2.22*hot*hot,0.018+0.46*hot*hot*hot);
		color = mix(color,vec3(0.27,0.47,0.86),0.52*root);
		vec3 soot = mix(vec3(0.15,0.073,0.035),vec3(0.048,0.053,0.071),smoothstep(0.25,0.78,pos.y));
		accumulated += trans*absorb*(fire_k*color+smoke_k*soot)/max(extinction,0.00001);
		trans *= 1.0-absorb;
		if (trans < 0.018) { break; }
	}
	ALPHA = 1.0-trans;
	ALBEDO = accumulated/max(ALPHA,0.00001);
}
