shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D fibers : repeat_enable, filter_linear_mipmap;
uniform float burn_front = 0.35;
uniform float glow = 1.0;
uniform bool long_strip;
varying float face;
void vertex() {
	float fold = sin(UV.x*24.0+UV.y*5.0)+0.45*sin(UV.x*42.0-UV.y*13.0);
	VERTEX.y += 0.017*fold + 0.022*sin(3.14159*UV.y);
	float edge = (long_strip ? UV.y : UV.x)-burn_front;
	VERTEX.y += 0.035*exp(-edge*edge*180.0)*(0.62+0.38*sin(UV.x*33.0+UV.y*17.0))*glow;
	VERTEX.z += 0.025*sin(UV.x*14.0)+0.007*sin(UV.x*39.0);
	face = fold;
}
void fragment() {
	vec2 uv = UV*vec2(long_strip?3.4:1.1,0.84);
	vec3 fiber = texture(fibers,uv*1.9).rgb;
	float edge = (long_strip?UV.y:UV.x)-burn_front+(fiber.b-0.52)*0.21+0.04*sin(18.0*UV.y+8.0*UV.x);
	float holes = edge+0.092+(fiber.g-0.48)*0.35;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec2 hem = min(UV,1.0-UV);
	float fray = 0.008+0.021*fiber.g+0.006*sin(51.0*UV.x+23.0*UV.y);
	ALPHA = step(-0.14,holes)*step(fray,min(hem.x*(long_strip?4.0:1.7),hem.y));
	vec2 thread = uv*vec2(248.,172.);
	vec2 filtered = 1.0-smoothstep(vec2(0.13),vec2(0.78),fwidth(thread));
	vec2 weave = cos(thread*6.28318)*filtered;
	float sack = 0.83+0.14*weave.x+0.10*weave.y+0.29*(fiber.b-0.5);
	vec3 flax = vec3(0.33,0.228,0.145)*sack;
	float black = 1.0-smoothstep(0.005,0.17,edge);
	ALBEDO = mix(flax,vec3(0.011,0.008,0.006)*(1.0+fiber.g+0.16*face),black);
	float hot_edge = exp(-abs(edge+0.012)*72.0)*smoothstep(0.2,0.66,fiber.b)*glow;
	EMISSION = vec3(3.4,0.42,0.035)*hot_edge;
	ROUGHNESS = 0.94;
}
