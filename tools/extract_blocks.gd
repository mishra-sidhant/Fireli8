extends SceneTree
## Offline input for the conservative occupancy bake. Read native compressed slices verbatim.
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1: quit(2); return
	DirAccess.make_dir_recursive_absolute(args[0])
	for key in ["plume","wick","pool","seam","stream","orb","corona","burst"]:
		var tex:=load("res://fire/art/%s.res"%key) as Texture3D
		var output:=FileAccess.open(args[0].path_join(key+".bc"),FileAccess.WRITE)
		if not tex or not output: quit(1); return
		for layer in tex.get_data(): output.store_buffer(layer.get_data())
		output.close()
	quit()
