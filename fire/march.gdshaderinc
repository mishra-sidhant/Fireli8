// Four conservative XZ bounds across the plume height. Keep the full-box sample
// lattice so changing the covered interval never changes spacing or jitter.
uniform vec4 x_min = vec4(0.0);
uniform vec4 x_max = vec4(1.0);
uniform vec4 z_min = vec4(0.0);
uniform vec4 z_max = vec4(1.0);
uniform bool skip_empty = true;

ivec2 sample_range(vec3 origin, vec3 inv_ray, float start, float ds, float jitter,
                   int steps, vec3 pad) {
	if (!skip_empty) { return ivec2(0,steps); }
	vec4 a = (x_min - pad.x - origin.x)*inv_ray.x;
	vec4 b = (x_max + pad.x - origin.x)*inv_ray.x;
	vec4 c = (z_min - pad.z - origin.z)*inv_ray.z;
	vec4 d = (z_max + pad.z - origin.z)*inv_ray.z;
	vec4 y0 = (vec4(0.0,0.25,0.5,0.75)-pad.y-origin.y)*inv_ray.y;
	vec4 y1 = y0+(0.25+2.0*pad.y)*inv_ray.y;
	vec4 lo = max(max(min(a,b),min(c,d)),min(y0,y1));
	vec4 hi = min(min(max(a,b),max(c,d)),max(y0,y1));
	bvec4 hit = greaterThanEqual(hi,lo);
	if (!any(hit)) { return ivec2(0); }
	lo = mix(vec4(1e6),lo,hit);
	hi = mix(vec4(-1e6),hi,hit);
	float enter = min(min(lo.x,lo.y),min(lo.z,lo.w));
	float leave = max(max(hi.x,hi.y),max(hi.z,hi.w));
	return clamp(ivec2(int(floor((enter-start)/ds-jitter)),int(ceil((leave-start)/ds-jitter))+1),ivec2(0),ivec2(steps));
}
