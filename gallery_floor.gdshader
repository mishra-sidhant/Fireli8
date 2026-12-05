shader_type spatial;
uniform vec4 floor_color : source_color = vec4(0.22,0.235,0.255,1.0);
varying vec2 floor_position;
void vertex() {
	floor_position=VERTEX.xz;
}
void fragment() {
	float fade=1.0-smoothstep(5.0,16.0,length(floor_position));
	ALBEDO=floor_color.rgb*fade;
	ROUGHNESS=0.86;
	SPECULAR=0.5*fade;
}
