extends SceneTree
## Fixed-step review for the standalone stage. This runner also works against the archived original.
var stage
var mode:="check"
var out_dir:=""
var samples:=360
var poses:=24
var filter_key:=""
var film:FileAccess
var failed:=false

func _initialize() -> void:
	call_deferred("_run")

func _draw() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--mode="): mode=arg.trim_prefix("--mode=")
		if arg.begins_with("--out="): out_dir=arg.trim_prefix("--out=")
		if arg.begins_with("--samples="): samples=maxi(100,int(arg.trim_prefix("--samples=")))
		if arg.begins_with("--poses="): poses=clampi(int(arg.trim_prefix("--poses=")),6,96)
		if arg.begins_with("--case="): filter_key=arg.trim_prefix("--case=")
	if out_dir.is_empty(): out_dir=ProjectSettings.globalize_path("res://.godot/review")
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	if "--4k" in args:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size=Vector2i(3840,2160)
	stage=preload("res://gallery.tscn").instantiate()
	root.add_child(stage)
	if "--linear" in args or mode=="audit":
		var environment:Environment=stage.get_world_3d().environment
		environment.glow_enabled=false
		environment.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	stage.hearth.set_process(false)
	stage.panel.hide()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for n in 30: await _draw()
	var size:=root.get_texture().get_size()
	print("DEVICE ",RenderingServer.get_video_adapter_name()," ",size)
	if "--4k" in args and size!=Vector2(3840,2160): quit(2); return
	if mode=="film":
		film=FileAccess.open(out_dir.path_join("gallery.mjpgs"),FileAccess.WRITE)
		if not film: quit(2); return
	if mode=="controls":
		stage.show_effect(3,0)
		stage.shape_menu.item_selected.emit(1)
		stage.fuel_menu.item_selected.emit(1)
		for i in 600:
			if not stage.loading: break
			await _draw()
		failed=stage.loading or stage.hearth.selected_form!=1 or stage.hearth.selected_fuel!=1
		var angle:float=stage.yaw+0.3
		stage.yaw=angle
		stage.fuel_menu.item_selected.emit(2)
		while stage.loading: await _draw()
		failed=failed or stage.yaw!=angle
		print("CONTROLS ",not failed)
	else:
		for fuel in 4:
			for form in 5:
				var key:="%d-%d"%[fuel,form]
				if not filter_key.is_empty() and key not in filter_key.split(","): continue
				stage.show_effect(form,fuel)
				if mode=="timing": await _timing(key)
				elif mode in ["paired","paired-original"]: await _paired(key)
				elif mode=="film": await _film(form,fuel)
				elif mode=="memory": await _memory(key)
				elif mode=="audit": await _audit(form,fuel,key)
				else: await _images(form,fuel,key)
	if film: film.close()
	stage.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)

func _images(form:int,fuel:int,key:String) -> void:
	var phases: Array=[1.17 if fuel!=3 or form not in [0,3] else 3.7]
	if mode in ["check","hash"]: phases.append_array([0.08,0.41,0.86,1.93,2.67,3.82,5.31])
	for n in phases.size():
		stage.show_effect(form,fuel)
		stage.hearth.advance(phases[n])
		if n>0:
			stage.yaw+=(n-3)*0.63
			stage.pitch+=0.075*(n%3)
			stage.distance*=0.56 if n==4 else 0.94
			if n==6:
				stage.distance=0.23
			stage.position_camera()
			stage.hearth.gust=1.0 if n%2 else 0.0
			if n==5: stage.hearth.target_strength=0.0
			stage.hearth.advance(0.19 if n==5 else 0.0)
		for i in 4: await _draw()
		var im:=root.get_texture().get_image()
		var digest:=HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(im.get_data())
		var name:="%s-%02d"%[key,n]
		print("PIX ",name," ",digest.finish().hex_encode())
		if mode in ["check","stills"] and im.save_png(out_dir.path_join(name+".png"))!=OK: failed=true

## Shader instrumentation visits the original samples, including those past the opacity cutoff.
## A missed non-neutral density sample paints the ray magenta, independent of exposure.
func _audit(form:int,fuel:int,key:String) -> void:
	var hearth=stage.hearth
	var camp:=form==0 and fuel==0
	var mesh:MeshInstance3D=hearth.volume if camp else hearth.study.flame
	var mat:ShaderMaterial=mesh.material_override
	var original:=mat.shader
	var code:=original.code
	var dense:=code.contains("#define FIRELIGHT_TRIM_ENDS")
	var include_source:="#include \"res://fire/study_march.gdshaderinc\""
	if code.contains(include_source):
		code=code.replace(include_source,FileAccess.get_file_as_string("res://fire/study_march.gdshaderinc"))
	code=code.replace("\r\n","\n")
	var token:="if (advance>0) { i+=advance-1; continue; }"
	var probe:="if (abs(code)<0.000001)" if camp else "vec2 physical ="
	var test:="abs(code)>=0.000001" if camp else "any(greaterThan(field_value,vec2(0.0)))"
	for required in [token,probe,"for (int i=span.x;","ALPHA = 1.0-trans;"]:
		if not code.contains(required): push_error("Audit shader anchor missing"); failed=true; return
	code=code.replace("void fragment()", "uniform bool positive_control;\nvoid fragment()")
	code=code.replace("for (int i=span.x;", "int until=-1; bool miss=false;\nfor (int i=span.x;")
	code=code.replace(token,"until=max(until,i+advance);")
	var skipped:="i<until"
	if dense:
		code=code.replace("#ifdef FIRELIGHT_TRIM_ENDS","#ifdef FIRELIGHT_TRIM_ENDS\n ivec2 full_span=span;")
		var trim_exit:="if (span.x>=span.y) { discard; }\n\t}\n#endif"
		if not code.contains(trim_exit): push_error("Missing end trim"); failed=true; return
		code=code.replace(trim_exit,"}\n ivec2 trimmed=span; span=full_span;\n#endif")
		skipped="(i<trimmed.x || i>=trimmed.y)"
	code=code.replace(probe,"if ("+skipped+" && ("+test+")) { miss=true; }\n"+probe)
	code=code.replace("{ break; }","{ }")
	code=code.left(code.find("ALPHA = 1.0-trans;"))+"ALPHA=(miss || positive_control)?1.0:0.0; ALBEDO=vec3(1.,0.,1.); }"
	var shader:=Shader.new()
	shader.code=code
	mat.shader=shader
	mat.set_shader_parameter("skip_empty",false)
	var count:=96 if camp else int(hearth.study.data.frames)
	for i in count:
		var frac:float=[0.002,0.49,0.998][i%3]
		var t:float=(i+frac)/(15.0 if camp else [17.0,19.0,22.0,20.0][fuel])
		if form==4: t=4.6*0.91*pow(minf(1.0,(i+frac)/63.0),1.0/0.78)
		hearth.clock_s=t
		if not camp: hearth.study.age=t
		hearth.wind=Vector2(0.68*sin(i*1.73),0.60*cos(i*1.13))
		hearth.advance(0.0)
		stage.frame_effect(form,fuel)
		stage.yaw+=float(i%13-6)*0.43
		if i%9==7: stage.distance=0.19
		stage.position_camera()
		mesh.visible=false
		await _draw()
		await _draw()
		var blank:=root.get_texture().get_image().get_data()
		mesh.visible=true
		if i==12:
			mat.set_shader_parameter("positive_control",true)
			await _draw()
			await _draw()
			if blank==root.get_texture().get_image().get_data():
				push_error("Invisible positive control "+key); failed=true
			mat.set_shader_parameter("positive_control",false)
		await _draw()
		await _draw()
		if blank!=root.get_texture().get_image().get_data():
			push_error("Skipped a contributing sample in %s frame %d"%[key,i]); failed=true; break
	mat.shader=original
	mat.set_shader_parameter("skip_empty",true)
	hearth.wind=Vector2(0.08,-0.025)
	print("AUDIT ",key," ",count," ",not failed)

func _timing(key:String) -> void:
	var wall:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	for i in 75:
		stage.hearth.advance(1.0/60)
		await _draw()
	for i in samples:
		var start:=Time.get_ticks_usec()
		stage.hearth.advance(1.0/60)
		await _draw()
		wall.append((Time.get_ticks_usec()-start)/1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	wall.sort()
	gpu.sort()
	var p50:=ceili(samples*.50)-1
	var p95:=ceili(samples*.95)-1
	var p99:=ceili(samples*.99)-1
	print("SHOT ",key," ",wall[p50]," ",wall[p95]," ",gpu[p50]," ",gpu[p95]," ",wall[p99]," ",gpu[p99])

func _paired(key:String) -> void:
	var mat:ShaderMaterial=stage.hearth.plume if stage.hearth.fuel_bed.visible else stage.hearth.study.material
	var optimized:=mat.shader
	var archived:=Shader.new()
	var against_original:=mode=="paired-original"
	if against_original:
		var sources:=ZIPReader.new()
		if sources.open("res://tools/original-renderer.zip")!=OK: failed=true; return
		var filename:="volume.gdshader" if stage.hearth.fuel_bed.visible else "study_volume.gdshader"
		archived.code=sources.read_file("fire/"+filename).get_string_from_utf8()
		sources.close()
	var deltas:=PackedFloat64Array()
	var wall_deltas:=PackedFloat64Array()
	for i in poses:
		stage.hearth.advance(3.624/poses)
		var map=mat.get_shader_parameter("empty_space")
		var grid=mat.get_shader_parameter("distance_frame")
		var times:=Vector2.ZERO
		var intervals:=Vector2.ZERO
		var first_image:=PackedByteArray()
		for n in 2:
			var on:=(i+n)%2
			if against_original:
				mat.shader=optimized if on else archived
				if on:
					mat.set_shader_parameter("empty_space",map)
					mat.set_shader_parameter("distance_frame",grid)
			else:
				mat.set_shader_parameter("skip_voids",on==1)
			var gpu:=PackedFloat64Array()
			var wall:=PackedFloat64Array()
			for j in 9:
				var start:=Time.get_ticks_usec()
				await _draw()
				if j>=4:
					wall.append((Time.get_ticks_usec()-start)/1000.0)
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			gpu.sort()
			wall.sort()
			times[on]=gpu[2]
			intervals[on]=wall[2]
			if against_original and i in [1,8,19]:
				var pixels:=root.get_texture().get_image().get_data()
				if n==0: first_image=pixels
				elif pixels!=first_image: push_error("Paired shader parity "+key); failed=true
		deltas.append(times.x-times.y)
		wall_deltas.append(intervals.x-intervals.y)
		if against_original:
			mat.shader=optimized
			mat.set_shader_parameter("empty_space",map)
			mat.set_shader_parameter("distance_frame",grid)
		else:
			mat.set_shader_parameter("skip_voids",true)
	deltas.sort()
	wall_deltas.sort()
	var a:=(poses-1)/2
	var b:=poses/2
	print("PAIRED ",key," ",(deltas[a]+deltas[b])*0.5," ",(wall_deltas[a]+wall_deltas[b])*0.5)

func _memory(key:String) -> void:
	var peak:=0
	for i in 40:
		stage.hearth.advance(1.0/60)
		await _draw()
		var total:=0
		for name in ["plume","wick","pool","stream","seam","orb","corona","burst"]:
			var tex:=ResourceLoader.get_cached_ref("res://fire/art/"+name+".res") as Texture3D
			if tex:
				var voxels:=tex.get_width()*tex.get_height()*tex.get_depth()
				total+=voxels/2 if tex.get_format()==Image.FORMAT_RGTC_R else voxels
		peak=maxi(peak,total)
	print("MEM ",key," ",peak," ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))

func _film(form:int,fuel:int) -> void:
	if fuel==3 and form in [0,3]: stage.hearth.advance(1.65)
	elif form in [0,1]: stage.hearth.advance(0.61)
	for n in 4: await _draw()
	for n in 108 if form==4 else (96 if form==3 else 72):
		stage.yaw+=0.0012
		stage.position_camera()
		stage.hearth.advance(1.0/30)
		await _draw()
		var jpg:=root.get_texture().get_image().save_jpg_to_buffer(0.95)
		film.store_32(jpg.size())
		film.store_buffer(jpg)
