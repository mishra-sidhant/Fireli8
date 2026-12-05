shader_type spatial;
uniform sampler2D charcoal : filter_linear_mipmap, repeat_enable;
uniform float glow = 1.0;
varying vec3 local;
varying vec4 seed;
void vertex() {
	seed = INSTANCE_CUSTOM;
	local = VERTEX;
	VERTEX *= 1.0 + 0.115*sin(dot(VERTEX,vec3(14.0,9.0,13.0))+seed.x*31.0);
}
void fragment() {
	vec3 grain = texture(charcoal, UV*vec2(0.58,0.31)+seed.xy).rgb;
	float plate = smoothstep(0.52,0.92,grain.b+0.23*seed.z);
	float hot = (0.013+grain.r*(0.34+0.64*grain.b)+plate*0.23)*smoothstep(0.22,0.91,seed.w)*glow;
	ALBEDO = vec3(0.017,0.014,0.012)*(0.48+grain.g*2.1)+vec3(0.22,0.21,0.20)*plate*(1.0-seed.w);
	ROUGHNESS = 0.93;
	EMISSION = vec3(2.3,0.26*hot,0.016*hot)*hot;
}
