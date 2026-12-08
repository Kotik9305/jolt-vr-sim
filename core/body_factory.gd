class_name BodyFactory
extends RefCounted

## Единственное место, где LabBody создаётся «вручную».
##
## Все параметры выставляются до add_child: в этот момент RigidBody3D
## получает коллайдер, меш и материал. После add_child менять форму
## бессмысленно — тело уже построено.

static var _next_id := 0


static func create(
	spec: BodySpec,
	parent: Node3D,
	xform: Transform3D = Transform3D.IDENTITY,
	body_name: String = ""
) -> LabBody:
	assert(spec != null, "BodyFactory: spec is null")
	assert(parent != null, "BodyFactory: parent is null")

	var body := LabBody.new()
	if body_name.is_empty():
		_next_id += 1
		body_name = "Body_%d" % _next_id
	body.name = body_name

	body.shape_type = spec.shape_type
	body.body_type = spec.body_type

	body.friction = spec.friction
	body.restitution = spec.restitution
	# REPLACE: нулевой linear_damp не должен подмешивать затухание проекта.
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = spec.linear_damping
	body.angular_damp = spec.angular_damping
	body.gravity_scale = spec.gravity_scale
	body.is_sensor = spec.is_sensor

	body.continuous_cd = spec.continuous
	body.contact_monitor = spec.contact_monitor
	if spec.contact_monitor:
		body.max_contacts_reported = 4
	body.collision_layer = spec.collision_layer
	body.collision_mask = spec.collision_mask

	body.lock_linear_x = spec.lock_linear_x
	body.lock_linear_y = spec.lock_linear_y
	body.lock_linear_z = spec.lock_linear_z
	body.lock_angular_x = spec.lock_angular_x
	body.lock_angular_y = spec.lock_angular_y
	body.lock_angular_z = spec.lock_angular_z

	_add_collision_shape(body, spec)
	body.transform = xform
	parent.add_child(body)

	var body_mass := spec.mass_override
	if body_mass <= 0.0:
		body_mass = _volume(spec) * maxf(spec.density, 0.001)
	body.set_mass_data(body_mass)

	_apply_visual(body, spec)
	return body


static func _add_collision_shape(body: LabBody, spec: BodySpec) -> void:
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = _make_shape(spec)
	body.add_child(collision)


static func _make_shape(spec: BodySpec) -> Shape3D:
	match spec.shape_type:
		LabBody.SPHERE:
			var sphere := SphereShape3D.new()
			sphere.radius = maxf(spec.sphere_radius, 0.001)
			return sphere
		LabBody.CAPSULE:
			var capsule := CapsuleShape3D.new()
			capsule.radius = maxf(spec.capsule_radius, 0.001)
			capsule.height = maxf(spec.capsule_height, capsule.radius * 2.0)
			return capsule
		LabBody.CYLINDER:
			var cylinder := CylinderShape3D.new()
			cylinder.radius = maxf(spec.cylinder_radius, 0.001)
			cylinder.height = maxf(spec.cylinder_height, 0.002)
			return cylinder
		LabBody.CONE:
			var cone := ConvexPolygonShape3D.new()
			cone.points = _cone_points(
				maxf(spec.cylinder_radius, 0.001),
				maxf(spec.cylinder_height, 0.002),
				maxi(spec.cylinder_sides, 3)
			)
			return cone
		_:
			var box := BoxShape3D.new()
			box.size = spec.box_size.max(Vector3.ONE * 0.001)
			return box


static func _cone_points(radius: float, height: float, sides: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	var half := height * 0.5
	for index in sides:
		var angle := TAU * float(index) / float(sides)
		points.append(Vector3(cos(angle) * radius, -half, sin(angle) * radius))
	points.append(Vector3(0.0, half, 0.0))
	return points


static func _volume(spec: BodySpec) -> float:
	match spec.shape_type:
		LabBody.SPHERE:
			var r := maxf(spec.sphere_radius, 0.001)
			return 4.0 / 3.0 * PI * r * r * r
		LabBody.CAPSULE:
			var r := maxf(spec.capsule_radius, 0.001)
			var h := maxf(spec.capsule_height, r * 2.0)
			return PI * r * r * (h - 2.0 * r) + 4.0 / 3.0 * PI * r * r * r
		LabBody.CYLINDER:
			var r := maxf(spec.cylinder_radius, 0.001)
			var h := maxf(spec.cylinder_height, 0.002)
			return PI * r * r * h
		LabBody.CONE:
			var r := maxf(spec.cylinder_radius, 0.001)
			var h := maxf(spec.cylinder_height, 0.002)
			return PI * r * r * h / 3.0
		_:
			var size := spec.box_size.max(Vector3.ONE * 0.001)
			return size.x * size.y * size.z


static func _apply_visual(body: LabBody, spec: BodySpec) -> void:
	if not spec.auto_visual:
		return
	var visual := MeshInstance3D.new()
	visual.name = "AutoVisual"
	visual.mesh = _make_mesh(spec)
	visual.material_override = _make_material(spec)
	body.add_child(visual)


static func _make_mesh(spec: BodySpec) -> Mesh:
	match spec.shape_type:
		LabBody.SPHERE:
			var sphere := SphereMesh.new()
			sphere.radius = maxf(spec.sphere_radius, 0.001)
			sphere.height = sphere.radius * 2.0
			return sphere
		LabBody.CAPSULE:
			var capsule := CapsuleMesh.new()
			capsule.radius = maxf(spec.capsule_radius, 0.001)
			capsule.height = maxf(spec.capsule_height, capsule.radius * 2.0)
			return capsule
		LabBody.CYLINDER:
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = maxf(spec.cylinder_radius, 0.001)
			cylinder.bottom_radius = cylinder.top_radius
			cylinder.height = maxf(spec.cylinder_height, 0.002)
			cylinder.radial_segments = maxi(spec.cylinder_sides, 3)
			return cylinder
		LabBody.CONE:
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = maxf(spec.cylinder_radius, 0.001)
			cone.height = maxf(spec.cylinder_height, 0.002)
			cone.radial_segments = maxi(spec.cylinder_sides, 3)
			return cone
		_:
			var box := BoxMesh.new()
			box.size = spec.box_size.max(Vector3.ONE * 0.001)
			return box


static func _make_material(spec: BodySpec) -> Material:
	if spec.material != null:
		return spec.material
	var material := StandardMaterial3D.new()
	material.albedo_color = spec.color
	material.roughness = 0.72
	return material
