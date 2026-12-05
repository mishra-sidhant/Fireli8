shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float clock_s;
uniform float strength = 1.0;
uniform vec2 wind;
uniform int shape;
uniform bool fabric_ash;
varying float heat;
void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float life = 1.1+1.9*seed.x;
	float cycles = clock_s/life+seed.y;
	float age = fract(cycles);
	float spin = fract(sin(dot(vec2(floor(cycles), seed.z),vec2(13.71,145.23)))*4518.39);
	float wave = 6.283185*(seed.y+age*(0.38+seed.w));
	vec3 p = vec3(cos(seed.z*62.8)*0.24,0.12,sin(seed.z*62.8)*0.21)*seed.w;
	p.y += age*(0.70+1.75*spin)*(1.0-0.29*age);
	p.xz += vec2(sin(wave),cos(wave))*age*(0.10+seed.w*0.15)+wind*age*age*2.5;
	if (shape==1) {
		p.x += -1.24+2.65*age;
		p.y = 0.26+p.y*(0.12+0.62*age);
	} else if (shape==2) {
		p.y = p.y*0.39-0.08;
		p.x -= 0.48*age;
	} else if (shape==3) {
		p.x += (seed.z-0.5)*2.65;
		p.y *= 0.65;
	} else if (shape==4) {
		p.xz += vec2(cos(wave),sin(wave))*age*(0.64+seed.w);
		p.y *= 1.2;
	}
	vec3 view_pos = (MODELVIEW_MATRIX*vec4(p,1.)).xyz;
	vec2 drift = (mat3(VIEW_MATRIX)*vec3(wind.x+0.09*cos(wave),0.87,wind.y)).xy;
	vec2 tangent = normalize(drift+vec2(0.0001));
	vec2 side = vec2(tangent.y,-tangent.x);
	float width = fabric_ash ? 0.003+0.005*abs(sin(wave*1.8)) : 0.0014+0.0024*seed.z;
	view_pos.xy += side*VERTEX.x*width + tangent*VERTEX.y*(0.003+0.014*spin);
	POSITION = PROJECTION_MATRIX*vec4(view_pos,1.0);
	heat = strength*smoothstep(0.0,0.12,age)*(1.0-smoothstep(0.30+0.3*spin,1.,age));
	heat *= smoothstep(0.40,0.68,spin)*(0.70+0.30*sin(age*19.0+seed.x));
	if (shape==3) { heat *= 1.0-smoothstep(clock_s*1.24-0.10,clock_s*1.24,p.x/2.95+0.5); }
}
void fragment() {
	float mask = max(0.0,1.0-dot(UV*2.0-1.0,UV*2.0-1.0));
	ALBEDO = (fabric_ash ? vec3(1.6,1.05,0.71) : vec3(6.0,0.7+1.7*heat,0.07))*heat;
	ALPHA = mask;
}
