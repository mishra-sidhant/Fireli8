shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D wood_color : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D charcoal : filter_linear_mipmap, repeat_enable;
uniform float glow = 1.0;
varying flat float grain_offset;
varying flat vec3 heart;
varying vec3 local;
varying vec3 local_normal;
void vertex() {
	heart = INSTANCE_CUSTOM.xyz;
	grain_offset = INSTANCE_CUSTOM.w;
	local = VERTEX;
	local_normal = NORMAL;
}
void fragment() {
	vec3 wood = texture(wood_color,UV).rgb;
	float angle = atan(local.z,local.y)/6.2831853;
	vec2 cyl = vec2(local.x*1.38+grain_offset,angle);
	vec3 char_map = texture(charcoal,cyl).rgb;
	float burn = 1.0-smoothstep(0.12,0.53,abs(local.x+0.085*sin(grain_offset*5.0)) + (char_map.b-0.5)*0.18);
	float ash = smoothstep(0.62,0.90,char_map.b)*smoothstep(-0.03,0.05,local.y);
	float fiber = dot(wood,vec3(0.21,0.72,0.07));
	ALBEDO = mix(wood*0.71,vec3(0.016,0.013,0.011)*(0.41+2.0*char_map.g+fiber),burn);
	ALBEDO += vec3(0.17,0.16,0.15)*ash*burn;
	ROUGHNESS = mix(0.82,0.94,burn);
	NORMAL_MAP = texture(wood_normal,UV).rgb;
	NORMAL_MAP_DEPTH = 1.1;
	float facing = smoothstep(-0.56,0.66,dot(normalize(local_normal),normalize(heart-local)));
	float scattered = smoothstep(0.34,0.76, char_map.b + texture(charcoal,cyl*0.36+0.2).g*0.22);
	float seam = char_map.r*burn*burn*(0.025+0.95*facing)*scattered*smoothstep(0.02,0.15,fiber+0.08*char_map.g);
	EMISSION = vec3(2.9,0.16+0.39*seam,0.012)*seam*glow;
}
