uniform sampler2D empty_space : filter_nearest, repeat_disable;
uniform int distance_frame;
uniform bool skip_voids=true;

float steps_per_cell(vec3 ray, vec2 shear, float stride) {
	// In normalized volume space, bound the fastest component after quadratic wind shear.
	float speed=max(abs(ray.x),max(abs(ray.y),abs(ray.z)))+2.01*max(abs(shear.x),abs(shear.y))*abs(ray.y);
	return 1.0/(16.0*stride*speed);
}

int clear_samples(vec3 uv, float strides) {
	ivec3 cell=clamp(ivec3(uv*16.0),ivec3(0),ivec3(15));
	int distance_cells=int(texelFetch(empty_space,ivec2(cell.x+16*cell.y,cell.z+16*distance_frame),0).r*255.0+0.5);
	if (distance_cells==0) { return 0; }
	// One cell is reserved for the exit face. Never move a contributing sample.
	return max(1,int(float(distance_cells-1)*strides));
}
