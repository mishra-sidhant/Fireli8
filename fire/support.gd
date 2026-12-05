extends RefCounted

const Bounds := preload("res://fire/art/support.json")
const Distances := preload("res://fire/art/distance_frames.json")
const DistanceMap := preload("res://fire/art/empty_space.png")
const PARAMS := [&"x_min",&"x_max",&"z_min",&"z_max"]

static func upload(mat: ShaderMaterial, field: String, frame: int) -> void:
	mat.set_shader_parameter(&"distance_frame",int(Distances.data[field])+frame)
	var slab: Array = Bounds.data[field][frame]
	for i in 4:
		var v: Array = slab[i]
		mat.set_shader_parameter(PARAMS[i],Vector4(v[0],v[1],v[2],v[3]))
