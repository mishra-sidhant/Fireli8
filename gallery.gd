extends Node3D

const Effects := preload("res://fire/study.gd")
@onready var hearth := $Fire
var camera := Camera3D.new()
var shape_menu := OptionButton.new()
var fuel_menu := OptionButton.new()
var panel := PanelContainer.new()
var focus := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var distance := 3.0
var paused := false
var loading := false

func _ready() -> void:
	var environment := Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color.BLACK
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color(0.63,0.67,0.72)
	environment.ambient_light_energy=0.45
	environment.tonemap_mode=Environment.TONE_MAPPER_ACES
	environment.glow_enabled=true
	environment.glow_intensity=0.33
	environment.glow_strength=0.65
	environment.glow_hdr_threshold=1.40
	var world:=WorldEnvironment.new()
	world.environment=environment
	add_child(world)
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-44,-148,0)
	light.light_color=Color(0.78,0.83,0.93)
	light.light_energy=0.34
	add_child(light)
	var ground:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(200,200)
	var material:=ShaderMaterial.new()
	material.shader=preload("res://gallery_floor.gdshader")
	plane.material=material
	ground.mesh=plane
	add_child(ground)
	add_child(camera)
	_controls()
	show_effect(Effects.Form.LINE,Effects.Fuel.WOOD)

func _controls() -> void:
	var overlay:=CanvasLayer.new()
	add_child(overlay)
	overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left=20
	panel.offset_top=-64
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.045,0.051,0.062,0.95)
	style.set_corner_radius_all(6)
	style.content_margin_left=14
	style.content_margin_right=12
	style.content_margin_top=6
	style.content_margin_bottom=6
	panel.add_theme_stylebox_override("panel",style)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	panel.add_child(row)
	for choice in Effects.FORM_NAMES: shape_menu.add_item(choice)
	for choice in Effects.FUEL_NAMES: fuel_menu.add_item(choice)
	for pair in [["Shape",shape_menu],["Fuel",fuel_menu]]:
		var label:=Label.new()
		label.text=pair[0]
		row.add_child(label)
		row.add_child(pair[1])
	var replay:=Button.new()
	replay.text="Replay"
	row.add_child(replay)
	shape_menu.item_selected.connect(func(i:int): request_effect(i,fuel_menu.selected))
	fuel_menu.item_selected.connect(func(i:int): request_effect(shape_menu.selected,i))
	replay.pressed.connect(func(): request_effect(shape_menu.selected,fuel_menu.selected))

func request_effect(form:int, fuel:int) -> void:
	shape_menu.select(form)
	fuel_menu.select(fuel)
	if loading: return
	loading=true
	while true:
		form=shape_menu.selected
		fuel=fuel_menu.selected
		var path: String="res://fire/art/plume.res" if form==0 and fuel==0 else Effects.FIELD_PATHS[Effects.field_for(form,fuel)]
		var field:=ResourceLoader.get_cached_ref(path) as Texture3D
		if not field:
			if ResourceLoader.load_threaded_request(path,"Texture3D")!=OK: break
			while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
			field=ResourceLoader.load_threaded_get(path) as Texture3D
			if not field: break
		if form==shape_menu.selected and fuel==fuel_menu.selected:
			show_effect(form,fuel,form!=hearth.selected_form,field)
			break
	shape_menu.select(hearth.selected_form)
	fuel_menu.select(hearth.selected_fuel)
	loading=false

func show_effect(form:int, fuel:int, reframe:=true, texture:Texture3D=null) -> void:
	hearth.select_effect(form,fuel,texture)
	shape_menu.select(form)
	fuel_menu.select(fuel)
	if reframe: frame_effect(form,fuel)

func frame_effect(form:int, fuel:int) -> void:
	focus=Vector3(-0.05,[0.40,0.48,0.84,0.34,1.17][form],0)
	var offset:=Vector3(0.48,0.39,2.90)
	camera.fov=39
	if form==Effects.Form.ANCHORED:
		camera.fov=35
		focus.x=-0.20
		offset=Vector3(0.85,0.36,2.24)
		if fuel in [Effects.Fuel.CLOTH,Effects.Fuel.GAS]:
			focus=Vector3(-0.03,0.23,0)
			offset=Vector3(0.49,0.38,1.57)
	elif form==Effects.Form.LINE: offset.y=0.70
	elif form==Effects.Form.BALL: offset*=0.88
	elif form==Effects.Form.BLAST: offset*=1.33
	distance=offset.length()
	yaw=atan2(offset.x,offset.z)
	pitch=asin(offset.y/distance)
	position_camera()

func position_camera() -> void:
	camera.position=focus+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(focus)

func _unhandled_input(event:InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		yaw-=event.relative.x*0.006
		pitch=clampf(pitch+event.relative.y*0.004,0.04,1.3)
		position_camera()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			distance=clampf(distance*(0.88 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.14),0.55,10)
			position_camera()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_BRACKETLEFT: request_effect(posmod(shape_menu.selected-1,5),fuel_menu.selected)
			KEY_BRACKETRIGHT: request_effect(posmod(shape_menu.selected+1,5),fuel_menu.selected)
			KEY_COMMA: request_effect(shape_menu.selected,posmod(fuel_menu.selected-1,4))
			KEY_PERIOD: request_effect(shape_menu.selected,posmod(fuel_menu.selected+1,4))
			KEY_ENTER: request_effect(shape_menu.selected,fuel_menu.selected)
			KEY_G: hearth.gust=1.0
			KEY_SPACE:
				paused=not paused
				hearth.set_process(not paused)
			KEY_H: panel.visible=not panel.visible
