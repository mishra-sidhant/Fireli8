extends Node3D
## One volume draw per effect, including the whole ground line. All lookup fields are 3D.
enum Form { ANCHORED, STREAM, BALL, LINE, BLAST }
enum Fuel { WOOD, PETROL, GAS, CLOTH }
const FORM_NAMES := ["Anchored fire","Fire jet","Fireball","Ground line","Fire blast"]
const FUEL_NAMES := ["Wood","Petrol","Gas","Cloth"]
const Catalog := preload("res://fire/art/gallery_fields.json")
const Support := preload("res://fire/support.gd")
const VolumeShader := preload("res://fire/study_volume.gdshader")
const DenseShader := preload("res://fire/study_dense.gdshader")
const COLORS_COOL := [Vector3(0.98,0.13,0.022),Vector3(1.30,0.105,0.012),
	Vector3(0.008,0.055,0.59),Vector3(0.82,0.11,0.029)]
const COLORS_HOT := [Vector3(4.8,2.52,0.67),Vector3(5.4,2.40,0.46),
	Vector3(0.091,0.90,2.46),Vector3(4.1,2.35,0.93)]
const LIGHT_COLORS := [Color(1.0,0.65,0.36),Color(1.0,0.57,0.25),
	Color(0.33,0.63,1.0),Color(1.0,0.73,0.51)]
const FLAME_K := [27.0,33.0,5.8,21.0]
const SOOT_K := [4.1,27.0,0.0,3.0]
const FIELD_PATHS := {
	"wick":"res://fire/art/wick.res","corona":"res://fire/art/corona.res",
	"seam":"res://fire/art/seam.res","stream":"res://fire/art/stream.res","burst":"res://fire/art/burst.res",
	"pool":"res://fire/art/pool.res","orb":"res://fire/art/orb.res"}

var form := Form.ANCHORED
var fuel := Fuel.WOOD
var material := ShaderMaterial.new()
var flame := MeshInstance3D.new()
var fabric := MeshInstance3D.new()
var fabric_mat := ShaderMaterial.new()
var timber_line := MultiMeshInstance3D.new()
var light_position := Vector3.ZERO
var light_energy := 0.0
var age := 0.0
var field := ""
var data: Dictionary
var last_frame := -1
var box_size := Vector3.ONE
var box_center := Vector3.ZERO
var baseline := 0.0
var use_dense_shader := false

func _ready() -> void:
	# These dense fields benefit from fewer distance lookups on this measured adapter.
	use_dense_shader = RenderingServer.get_video_adapter_name()=="AMD Radeon(TM) Graphics"
	material.shader = VolumeShader
	material.set_shader_parameter("empty_space",Support.DistanceMap)
	material.render_priority = 2
	flame.mesh = BoxMesh.new()
	flame.material_override = material
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
	var weave := PlaneMesh.new()
	weave.size = Vector2.ONE
	weave.subdivide_width = 64
	weave.subdivide_depth = 24
	fabric.mesh = weave
	fabric_mat.shader = preload("res://fire/fabric.gdshader")
	fabric_mat.set_shader_parameter("fibers",preload("res://fire/art/charcoal.png"))
	fabric.material_override = fabric_mat
	add_child(fabric)
	add_child(timber_line)

func set_timber(mesh: Mesh, mat: Material) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = 7
	for i in 7:
		var x := (i-3)*0.36
		var scale_m := 0.55+0.08*sin(2.43*i)
		var basis := Basis(Vector3.UP,sin(2.71*i)*0.38).scaled_local(Vector3(scale_m,1.65*scale_m,1.4*scale_m))
		var pose := Transform3D(basis,Vector3(x,0.042,-0.075*sin(i*1.33)))
		var hot_center := pose.affine_inverse()*Vector3(x,0.09,0)
		batch.set_instance_transform(i,pose)
		batch.set_instance_custom_data(i,Color(hot_center.x,hot_center.y,hot_center.z,i*0.371))
	timber_line.multimesh = batch
	timber_line.material_override = mat

static func field_for(next_form: int, next_fuel: int) -> String:
	var anchored: String = ["wick","pool","corona","wick"][next_fuel]
	return [anchored,"stream","orb","seam","burst"][next_form]

func select(next_form: int, next_fuel: int, ready_texture: Texture3D = null) -> void:
	form = next_form as Form
	fuel = next_fuel as Fuel
	age = 0.0
	last_frame = -1
	var key := field_for(form,fuel)
	var shader:=DenseShader if use_dense_shader and form in [Form.STREAM,Form.BALL] else VolumeShader
	if material.shader!=shader:
		material.shader=shader
		material.set_shader_parameter("empty_space",Support.DistanceMap)
	if key != field:
		field = key
		data = Catalog.data[field]
		material.set_shader_parameter("field",ready_texture if ready_texture else load(FIELD_PATHS[key]))
		var sizes: Array = data["size"]
		material.set_shader_parameter("inset",Vector3(0.5/sizes[0],0.5/sizes[1],0.5/sizes[2]))
		material.set_shader_parameter("tile_size",Vector3(0.25,0.25,16.0/data.frames))
		if data.bounds.is_empty():
			for suffix in ["a","b"]:
				material.set_shader_parameter("scale_"+suffix,Vector3.ONE)
				material.set_shader_parameter("offset_"+suffix,Vector3.ZERO)
		baseline = 0.0
		for value in data.light:
			baseline += float(value)/data.frames
	material.set_shader_parameter("form",form)
	material.set_shader_parameter("fuel",fuel)
	material.set_shader_parameter("cool",COLORS_COOL[fuel])
	material.set_shader_parameter("hot",COLORS_HOT[fuel])
	var flame_k: float = FLAME_K[fuel]
	if fuel==Fuel.GAS and form==Form.LINE: flame_k *= 1.85
	material.set_shader_parameter("flame_k",flame_k)
	material.set_shader_parameter("soot_k",SOOT_K[fuel]*(1.85 if form==Form.BLAST and fuel==Fuel.PETROL else 1.0))
	var is_line := form==Form.LINE
	fabric.visible = fuel==Fuel.CLOTH and (is_line or form==Form.ANCHORED)
	fabric.scale = Vector3(2.85 if is_line else 1.05,1.0,0.56)
	fabric.position.y = 0.024
	fabric_mat.set_shader_parameter("long_strip",is_line)
	timber_line.visible = fuel==Fuel.WOOD and is_line
	flame.rotation = Vector3.ZERO

func _frame(i: int, j: int) -> void:
	var layers: float = data.frames/16.0
	material.set_shader_parameter("tile_a",Vector3(i%4*0.25,(i/4%4)*0.25,(i/16)/layers))
	material.set_shader_parameter("tile_b",Vector3(j%4*0.25,(j/4%4)*0.25,(j/16)/layers))
	Support.upload(material,field,i)
	last_frame = i
	box_center = Vector3(0.5,0.5,0.5)
	box_size = Vector3.ONE
	if data.bounds.is_empty():
		return
	var a: Array = data.bounds[i]
	var b: Array = data.bounds[j]
	var lo_a := Vector3(a[0],a[1],a[2])
	var lo_b := Vector3(b[0],b[1],b[2])
	var size_a := Vector3(a[3],a[4],a[5])-lo_a
	var size_b := Vector3(b[3],b[4],b[5])-lo_b
	var lo := lo_a.min(lo_b)
	box_size = (lo_a+size_a).max(lo_b+size_b)-lo
	box_center = lo+0.5*box_size
	material.set_shader_parameter("scale_a",box_size/size_a)
	material.set_shader_parameter("scale_b",box_size/size_b)
	material.set_shader_parameter("offset_a",(lo-lo_a)/size_a)
	material.set_shader_parameter("offset_b",(lo-lo_b)/size_b)

func advance(dt: float, strength: float, warmth: float, wind: Vector2, budget: int) -> void:
	age += dt
	var frame_count: int = data.frames
	var index := fmod(age*[17.0,19.0,22.0,20.0][fuel],frame_count)
	var size_m := Vector3.ONE
	var origin := Vector3.ZERO
	var energy := 1.0
	var opacity := strength
	var burn := minf(age/8.0,1.0)
	var front := lerpf(-0.04,1.12,burn)
	if form==Form.ANCHORED:
		if fuel==Fuel.GAS:
			size_m = Vector3(0.75,0.58,0.75)
		elif fuel==Fuel.CLOTH:
			size_m = Vector3(0.52,0.65,0.59)
			origin.x = clampf(front-0.5,-0.52,0.52)
		else:
			size_m = Vector3(1.48,1.30,1.36)
	elif form==Form.STREAM:
		size_m = Vector3(2.65,1.07,0.85)
		if fuel==Fuel.GAS: size_m *= Vector3(0.92,0.70,0.65)
		if fuel==Fuel.CLOTH: size_m *= Vector3(0.91,0.85,0.73)
		origin.y = 0.06
	elif form==Form.LINE:
		size_m = Vector3(2.95,0.86,0.66)
		if fuel==Fuel.GAS: size_m.y *= 0.64
		if fuel==Fuel.CLOTH:
			size_m.y *= 0.66
			origin.z = (front-0.5)*0.49
	elif form==Form.BALL:
		var t := fmod(age,3.75)/3.75
		var r: float = (0.80+0.23*sin(t*PI))*[1.0,1.04,0.83,0.88][fuel]
		size_m = Vector3.ONE*r
		origin = Vector3(lerpf(-0.83,0.82,t),0.70+0.27*sin(t*PI),0.10*sin(t*TAU))
		flame.rotation = Vector3(0.15*sin(t*TAU),t*2.9,-0.25-t*1.28)
		energy = smoothstep(0.0,0.07,t)*(1.0-smoothstep(0.54,0.96,t))
		opacity *= smoothstep(0.0,0.06,t)*(1.0-smoothstep(0.82,0.99,t))
	else:
		var t := fmod(age,4.6)/4.6
		index = minf(63.0,63.0*pow(minf(t/0.91,1.0),0.78))
		size_m = Vector3(2.25,2.95,2.25)*[1.0,1.05,0.83,0.88][fuel]
		energy = (0.89+2.0*exp(-t*29.0))*(1.0-smoothstep(0.21 if fuel==Fuel.PETROL else 0.30,0.77,t))
		opacity *= smoothstep(0.0,0.015,t)*(1.0-smoothstep(0.68,0.98,t))
	if fabric.visible:
		fabric_mat.set_shader_parameter("burn_front",front)
		fabric_mat.set_shader_parameter("glow",warmth)
		opacity *= smoothstep(0.0,0.06,burn)*(1.0-smoothstep(0.87,1.0,burn))
	var i := int(index)
	var j := mini(i+1,frame_count-1) if field=="burst" else (i+1)%frame_count
	if last_frame!=i: _frame(i,j)
	if form==Form.BALL:
		flame.position = origin
		flame.scale = size_m*Vector3(1.05,1.04,1.0)
	else:
		flame.position = origin+(box_center-Vector3(0.5,0.0,0.5))*size_m
		flame.scale = box_size*size_m
	material.set_shader_parameter("metric",flame.scale)
	material.set_shader_parameter("phase",index-i)
	material.set_shader_parameter("brightness",energy)
	if form==Form.LINE:
		material.set_shader_parameter("line_front",minf(1.12,age*1.24))
	material.set_shader_parameter("density",opacity)
	material.set_shader_parameter("shear",wind*(0.28 if form==Form.STREAM or field=="burst" else 0.86))
	material.set_shader_parameter("budget",budget)
	flame.visible = opacity>0.002
	var lum := lerpf(data.light[i],data.light[j],index-i)/maxf(0.00001,baseline)
	light_position = flame.position
	if form==Form.LINE:
		light_position.y = 0.23
		light_position.x = (minf(1.0,age*1.24)*0.5-0.5)*size_m.x
	if form==Form.ANCHORED: light_position.y = size_m.y*0.24
	light_energy = opacity*energy*clampf(sqrt(maxf(lum,0.0)),0.15,2.8)*[0.76,0.81,0.07,0.42][fuel]
