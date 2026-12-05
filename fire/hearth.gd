extends Node3D
## Place the origin at ground level. Wind is local XZ, in normalized plume widths.
@export var wind := Vector2(0.08, -0.025)
@export_range(16, 96, 1) var ray_budget := 48
@export_enum("Anchored fire","Fire jet","Fireball","Ground line","Fire blast") var initial_form := 0
@export_enum("Wood","Petrol","Gas","Cloth") var initial_fuel := 0

const Timber := preload("res://fire/art/timber.glb")
const PLUME_PATH := "res://fire/art/plume.res"
const Radiance := preload("res://fire/art/radiance.json")
const Charcoal := preload("res://fire/art/charcoal.png")
const Study := preload("res://fire/study.gd")
const Support := preload("res://fire/support.gd")
var selected_form := 0
var selected_fuel := 0
var study: Study
var field_frame := -1
var fuel_bed := Node3D.new()
var timber_mesh: Mesh
var plume := ShaderMaterial.new()
var wood := ShaderMaterial.new()
var coal := ShaderMaterial.new()
var sparks := ShaderMaterial.new()
var bounce := OmniLight3D.new()
var volume := MeshInstance3D.new()
var spark_cloud: MultiMeshInstance3D
var clock_s := 0.0
var strength := 1.0
var target_strength := 1.0
var residual_heat := 1.0
var gust := 0.0
var radiance: Array

func _ready() -> void:
	radiance = Radiance.data
	plume.shader = preload("res://fire/volume.gdshader")
	plume.set_shader_parameter("empty_space",Support.DistanceMap)
	plume.set_shader_parameter("turbulence", preload("res://fire/art/eddies.png"))
	var box := BoxMesh.new()
	volume.mesh = box
	volume.position.y = 0.735
	volume.scale = Vector3(1.08,1.46,1.08)
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	volume.material_override = plume
	plume.render_priority = 2
	add_child(volume)
	wood.shader = preload("res://fire/char.gdshader")
	wood.set_shader_parameter("wood_color", preload("res://fire/art/timber.jpg"))
	wood.set_shader_parameter("wood_normal", preload("res://fire/art/timber_normal.jpg"))
	wood.set_shader_parameter("charcoal", Charcoal)
	coal.shader = preload("res://fire/coal.gdshader")
	coal.set_shader_parameter("charcoal", Charcoal)
	add_child(fuel_bed)
	_build_fuel()
	sparks.shader = preload("res://fire/sparks.gdshader")
	sparks.render_priority = 3
	_build_instances(true)
	_build_instances(false)
	bounce.position = Vector3(0.025,0.37,0)
	bounce.light_color = Color(1.0,0.66,0.36)
	bounce.omni_range = 5.5
	bounce.omni_attenuation = 1.65
	bounce.shadow_enabled = true
	bounce.light_size = 0.11
	bounce.shadow_blur = 1.5
	bounce.shadow_bias = 0.035
	bounce.shadow_normal_bias = 0.55
	add_child(bounce)
	if initial_form==0 and initial_fuel==0:
		plume.set_shader_parameter("plume",load(PLUME_PATH))
		advance(0.0)
	else:
		select_effect(initial_form,initial_fuel)

func _build_fuel() -> void:
	var model := Timber.instantiate()
	var mesh: Mesh = model.find_children("*","MeshInstance3D",true,false)[0].mesh if not model is MeshInstance3D else model.mesh
	model.free()
	timber_mesh = mesh
	# Nested, crossed pieces. Each end of a raised log rests on the two base pieces.
	var settings := [
		[Vector3(-0.02,0.073,-0.17),Vector3(9,9,3),1.09],
		[Vector3(0.01,0.073,0.17),Vector3(179,-12,-3),0.99],
		[Vector3(-0.20,0.14,0.01),Vector3(47,73,6),0.84],
		[Vector3(0.19,0.15,-0.01),Vector3(-68,64,-6),0.90],
		[Vector3(0.04,0.205,-0.04),Vector3(209,-19,-11),0.72]]
	var logs := MultiMesh.new()
	logs.transform_format = MultiMesh.TRANSFORM_3D
	logs.use_custom_data = true
	logs.mesh = mesh
	logs.instance_count = settings.size()
	for i in settings.size():
		var angles: Vector3 = settings[i][1]
		var basis := Basis.from_euler(angles*PI/180.0).scaled_local(Vector3(1.0,1.8,1.68)*float(settings[i][2]))
		var pose := Transform3D(basis,settings[i][0])
		var hot_center := pose.affine_inverse()*Vector3(0,0.11,0)
		logs.set_instance_transform(i,pose)
		logs.set_instance_custom_data(i,Color(hot_center.x,hot_center.y,hot_center.z,i*0.371))
	var group := MultiMeshInstance3D.new()
	group.multimesh = logs
	group.material_override = wood
	fuel_bed.add_child(group)

func _build_instances(is_spark: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 62582 if is_spark else 2914
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	if is_spark:
		batch.mesh = QuadMesh.new()
		batch.custom_aabb = AABB(Vector3(-1.6,0,-1.6), Vector3(3.2,3.1,3.2))
	else:
		var pebble := SphereMesh.new()
		pebble.radial_segments = 9
		pebble.rings = 4
		batch.mesh = pebble
	batch.instance_count = 84 if is_spark else 93
	for i in batch.instance_count:
		var xf := Transform3D.IDENTITY
		if not is_spark:
			var r := sqrt(rng.randf())
			var angle := rng.randf()*TAU
			var s := rng.randf_range(0.036,0.11)*(1.1-0.36*r)
			xf.basis = Basis(Vector3.UP,angle).scaled_local(Vector3(s*1.4,s*0.59,s))
			xf.origin = Vector3(cos(angle)*0.52*r,0.016+0.028*(1.0-r),sin(angle)*0.40*r)
		batch.set_instance_transform(i,xf)
		batch.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	var group := MultiMeshInstance3D.new()
	group.multimesh = batch
	group.material_override = sparks if is_spark else coal
	if is_spark:
		spark_cloud = group
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_spark:
		add_child(group)
	else:
		fuel_bed.add_child(group)

func _ensure_study() -> void:
	if not study:
		study = Study.new()
		add_child(study)
		study.set_timber(timber_mesh,wood)

func prepare_gallery(texture: Texture3D) -> void:
	_ensure_study()
	study.select(Study.Form.STREAM,Study.Fuel.WOOD,texture)
	study.hide()

## Select a shape and fuel by Study.Form / Study.Fuel. Selecting again replays the effect.
func select_effect(form: int, fuel: int, ready_texture: Texture3D = null) -> void:
	selected_form = clampi(form,0,Study.Form.BLAST)
	selected_fuel = clampi(fuel,0,Study.Fuel.CLOTH)
	var original := selected_form==Study.Form.ANCHORED and selected_fuel==Study.Fuel.WOOD
	fuel_bed.visible = original
	volume.visible = original
	spark_cloud.visible = selected_fuel in [Study.Fuel.WOOD,Study.Fuel.CLOTH]
	spark_cloud.position = Vector3.ZERO
	sparks.set_shader_parameter("shape",selected_form)
	sparks.set_shader_parameter("fabric_ash",selected_fuel==Study.Fuel.CLOTH)
	target_strength = 1.0
	strength = 1.0
	residual_heat = 1.0
	clock_s = 0.0
	gust = 0.0
	field_frame = -1
	bounce.visible = true
	bounce.light_color = Study.LIGHT_COLORS[selected_fuel]
	bounce.light_specular = 0.24 if selected_fuel==Study.Fuel.PETROL and selected_form==Study.Form.ANCHORED else 0.5
	if original:
		bounce.position = Vector3(0.025,0.37,0)
		if plume.get_shader_parameter("plume")==null:
			plume.set_shader_parameter("plume",ready_texture if ready_texture else load(PLUME_PATH))
		if study:
			study.hide()
			study.material.set_shader_parameter("field",null)
			study.field=""
	else:
		plume.set_shader_parameter("plume",null)
		_ensure_study()
		study.show()
		study.select(selected_form,selected_fuel,ready_texture)
	advance(0.0)

func _process(dt: float) -> void:
	advance(dt)

func _tile(i: int) -> Vector3:
	return Vector3(i%4,i/4%4,i/16)/Vector3(4,4,6)

func advance(dt: float) -> void:
	if target_strength <= 0.0 and strength <= 0.0 and residual_heat <= 0.0:
		return
	clock_s = fmod(clock_s+dt, 1920.0)
	strength = move_toward(strength,target_strength,dt*(0.65 if target_strength>strength else 1.6))
	residual_heat = move_toward(residual_heat,target_strength,dt*(0.6 if target_strength>residual_heat else 0.11))
	gust = move_toward(gust,0.0,dt*0.18)
	var breeze := wind*(1.0+0.27*sin(clock_s*1.9))+Vector2(gust*0.31,gust*0.05)
	if study and study.visible:
		study.advance(dt,strength,residual_heat,breeze,ray_budget)
		bounce.position = study.light_position
		bounce.light_energy = study.light_energy
		bounce.visible = bounce.light_energy>0.0001
		if study.timber_line.visible: wood.set_shader_parameter("glow",residual_heat)
		if selected_fuel in [Study.Fuel.WOOD,Study.Fuel.CLOTH]:
			spark_cloud.visible = study.flame.visible
			spark_cloud.position = study.light_position if selected_form==Study.Form.BALL else Vector3.ZERO
			if selected_form==Study.Form.ANCHORED: spark_cloud.position.x = study.flame.position.x
			sparks.set_shader_parameter("clock_s",clock_s)
			sparks.set_shader_parameter("wind",breeze)
			sparks.set_shader_parameter("strength",minf(1.0,study.light_energy*1.6))
		return
	var phase := fmod(clock_s*15.0,96.0)
	var i := int(phase)
	var next := (i+1)%96
	var brightness := lerpf(radiance[i],radiance[next],phase-i)
	if i != field_frame:
		plume.set_shader_parameter("tile_a",_tile(i))
		plume.set_shader_parameter("tile_b",_tile(next))
		Support.upload(plume,"plume",i)
		field_frame = i
	plume.set_shader_parameter("phase",phase-i)
	plume.set_shader_parameter("roll",fmod(clock_s*0.38,1.0))
	plume.set_shader_parameter("wind",breeze)
	plume.set_shader_parameter("strength",strength)
	var camera := get_viewport().get_camera_3d()
	var distance := camera.global_position.distance_to(global_position) if camera else 2.0
	plume.set_shader_parameter("budget",clampi(roundi(ray_budget*2.9/maxf(distance,2.9)),18,ray_budget))
	volume.visible = strength>0.002
	spark_cloud.visible = volume.visible
	sparks.set_shader_parameter("clock_s",clock_s)
	sparks.set_shader_parameter("wind",breeze)
	sparks.set_shader_parameter("strength",strength)
	var glow := residual_heat*(0.87+0.14*brightness+0.16*gust)
	wood.set_shader_parameter("glow",glow)
	coal.set_shader_parameter("glow",glow)
	bounce.light_energy = (0.72*strength*brightness+0.065*residual_heat)*(1.0+0.06*gust)
	bounce.visible = bounce.light_energy>0.0001
