extends Node

## Headless-тесты ядра. Запуск:
##   godot --headless --path . res://tests/test_lab.tscn
## Код выхода 0 — все тесты прошли, 1 — есть провалы.
##
## Физику шагает сам Godot/Jolt, поэтому тесты ждут physics_frame, а не
## вызывают lab.step() вручную.

var _passed := 0
var _failed := 0


func _ready() -> void:
	print("\n=== LAB CORE TESTS ===")
	await _run_all()
	print("\nRESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _run_all() -> void:
	await _test_free_fall()
	await _test_floor_collision()
	await _test_mass_override()
	await _test_grab()
	await _test_player_collision()
	await _test_clear_dynamic()
	await _test_incline()
	await _test_incline_angle_change()
	await _test_replay()


func _test_free_fall() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)

	var spec := BodySpec.new()
	spec.body_type = LabBody.DYNAMIC
	spec.shape_type = LabBody.BOX
	spec.box_size = Vector3.ONE * 0.2
	spec.mass_override = 1.0
	spec.auto_visual = false
	var body := lab.create_body(spec, null, _at(0.0, 10.0, 0.0), "FallBody")

	var start_y := body.global_position.y
	await _wait_steps(lab, 60)

	var dropped := start_y - body.global_position.y
	var speed := body.linear_velocity.y
	_check("free_fall_distance", absf(dropped - 4.905) < 0.25, "dropped=%.3f" % dropped)
	_check("free_fall_speed", absf(speed + 9.81) < 0.2, "vy=%.3f" % speed)
	_cleanup(lab)


func _test_floor_collision() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)
	var floor_spec := _static_box(Vector3(10.0, 1.0, 10.0))
	lab.create_body(floor_spec, null, _at(0.0, -0.5, 0.0), "Floor")

	var spec := BodySpec.new()
	spec.body_type = LabBody.DYNAMIC
	spec.box_size = Vector3.ONE * 0.5
	spec.mass_override = 2.0
	spec.auto_visual = false
	spec.friction = 0.8
	var body := lab.create_body(spec, null, _at(0.0, 2.0, 0.0), "DropBox")

	await _wait_steps(lab, 150)

	var y := body.global_position.y
	_check("floor_rest", absf(y - 0.25) < 0.1, "y=%.3f" % y)
	_check("floor_not_sunk", y > 0.15, "y=%.3f" % y)
	_cleanup(lab)


func _test_mass_override() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)
	var spec := BodySpec.new()
	spec.body_type = LabBody.DYNAMIC
	spec.box_size = Vector3.ONE * 0.3
	spec.density = 500.0
	spec.mass_override = 2.5
	spec.auto_visual = false
	var body := lab.create_body(spec, null, _at(0.0, 3.0, 0.0), "MassBody")
	_check("mass_override", absf(body.mass - 2.5) < 0.01, "mass=%.3f" % body.mass)
	_cleanup(lab)


func _test_grab() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)
	lab.create_body(_static_box(Vector3(10.0, 1.0, 10.0)), null, _at(0.0, -0.5, 0.0), "Floor")

	var spec := BodySpec.new()
	spec.body_type = LabBody.DYNAMIC
	spec.box_size = Vector3.ONE * 0.25
	spec.mass_override = 2.0
	spec.auto_visual = false
	var box := lab.create_body(spec, null, _at(0.0, 0.5, 0.0), "GrabBox")

	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = Vector3(0.0, 0.5, 2.0)

	var grab := GrabController.new()
	grab.setup(lab)
	var pointer := Pointer.new()
	pointer.update_from_camera(camera, 4.0)

	for i in 90:
		pointer.update_from_camera(camera, 4.0)
		grab.update(pointer, true)
		await _wait_steps(lab, 1)

	_check("grab_started", grab.is_holding(), "held=%s" % grab.get_held_name())
	_check("grab_holds_height", absf(box.global_position.y - 0.5) < 0.18, "y=%.3f" % box.global_position.y)

	camera.global_position = Vector3(1.0, 0.5, 2.0)
	for i in 120:
		pointer.update_from_camera(camera, 4.0)
		grab.update(pointer, true)
		await _wait_steps(lab, 1)
	_check("grab_follows", box.global_position.x > 0.55, "x=%.3f" % box.global_position.x)

	grab.release()
	_check("grab_released", not grab.is_holding())

	var heavy_spec := BodySpec.new()
	heavy_spec.body_type = LabBody.DYNAMIC
	heavy_spec.box_size = Vector3.ONE * 0.4
	heavy_spec.mass_override = 55.0
	heavy_spec.auto_visual = false
	var heavy := lab.create_body(heavy_spec, null, _at(1.0, 0.5, 0.0), "HeavyBox")
	camera.global_position = Vector3(1.0, 0.5, 2.0)
	pointer.update_from_camera(camera, 4.0)
	grab.update(pointer, true)
	_check("grab_heavy_rejected", not grab.is_holding(), "mass=%.1f" % heavy.mass)

	remove_child(camera)
	camera.free()
	_cleanup(lab)


func _test_player_collision() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)
	lab.create_body(_static_box(Vector3(10.0, 1.0, 10.0)), null, _at(0.0, -0.5, 0.0), "Floor")
	lab.create_body(_static_box(Vector3(10.0, 3.0, 0.2)), null, _at(0.0, 1.5, -2.0), "Wall")

	var player_scene := load("res://scenes/lab/Player.tscn") as PackedScene
	var fps := player_scene.instantiate() as FpsRig
	lab.add_actor(fps)
	fps.spawn_at(Vector3(0.0, 0.9, 0.0), 0.0)

	for i in 180:
		fps.move(Vector2(0.0, -1.0), false, LabWorld.FIXED_DELTA)
		await _wait_steps(lab, 1)

	var z := fps.global_position.z
	_check("player_floor", fps.is_on_floor(), "y=%.3f" % fps.global_position.y)
	_check("player_wall_stop", z > -1.75 and z < -1.35, "z=%.3f" % z)
	_cleanup(lab)


func _test_clear_dynamic() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)
	lab.create_body(_static_box(Vector3(10.0, 1.0, 10.0)), null, _at(0.0, -0.5, 0.0), "Floor")
	for i in 20:
		var spec := BodySpec.new()
		spec.body_type = LabBody.DYNAMIC
		spec.box_size = Vector3.ONE * 0.2
		spec.auto_visual = false
		lab.create_body(spec, null, _at(-2.0 + i * 0.2, 1.0, 0.0), "Box%d" % i)

	var before := lab.get_dynamic_body_count()
	var removed := lab.clear_dynamic_bodies()
	_check("clear_dynamic_removed", removed == 20, "removed=%d" % removed)
	_check("clear_dynamic_empty", lab.get_dynamic_body_count() == 0, "before=%d" % before)
	_check("static_survived", lab.get_body_count() == 1, "bodies=%d" % lab.get_body_count())

	# Спавн на месте удалённых не должен «взорваться».
	var spec := BodySpec.new()
	spec.body_type = LabBody.DYNAMIC
	spec.box_size = Vector3.ONE * 0.2
	spec.auto_visual = false
	var fresh := lab.create_body(spec, null, _at(0.0, 1.0, 0.0), "Fresh")
	await _wait_steps(lab, 60)
	_check("respawn_stable", is_finite(fresh.global_position.y) and fresh.global_position.y > 0.0,
		"y=%.3f" % fresh.global_position.y)
	_cleanup(lab)


func _test_incline() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)
	var experiment := _make_experiment(lab)

	var start_x := experiment.block.position.x
	await _wait_steps(lab, 60)
	_check("incline_holds", absf(experiment.block.position.x - start_x) < 0.01,
		"x=%.4f start=%.4f" % [experiment.block.position.x, start_x])

	experiment.start_run()
	for i in 700:
		await _wait_steps(lab, 1)
		if not experiment.is_running():
			break

	var theory_20 := experiment.get_theoretical_acceleration()
	var measured_20 := experiment.get_measured_acceleration()
	print("INCLINE 20: measured=%.3f theory=%.3f" % [measured_20, theory_20])
	_check("incline_finished", experiment.state == InclineExperiment.State.FINISHED,
		"state=%s" % experiment.get_state_name())
	_check("incline_time", experiment.get_run_time() > 0.1,
		"t=%.3f" % experiment.get_run_time())
	_check("incline_acceleration_20", absf(measured_20 - theory_20) < theory_20 * 0.10,
		"meas=%.3f theory=%.3f" % [measured_20, theory_20])

	experiment.set_angle_deg(30.0)
	_check("incline_angle_set", is_equal_approx(experiment.angle_deg, 30.0))
	_check("incline_reset_after_angle", experiment.state == InclineExperiment.State.IDLE,
		"state=%s" % experiment.get_state_name())

	experiment.start_run()
	for i in 700:
		await _wait_steps(lab, 1)
		if not experiment.is_running():
			break
	var theory_30 := experiment.get_theoretical_acceleration()
	var measured_30 := experiment.get_measured_acceleration()
	print("INCLINE 30: measured=%.3f theory=%.3f" % [measured_30, theory_30])
	_check("incline_acceleration_30", absf(measured_30 - theory_30) < theory_30 * 0.10,
		"meas=%.3f theory=%.3f" % [measured_30, theory_30])

	experiment.reset_run()
	_check("incline_reset", experiment.state == InclineExperiment.State.IDLE
		and absf(experiment.block.position.x - experiment.get_start_x()) < 0.01,
		"state=%s x=%.4f" % [experiment.get_state_name(), experiment.block.position.x])

	_cleanup(lab)


func _test_incline_angle_change() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)
	var experiment := _make_experiment(lab)

	# Брусок стоит на доске под 20°, затем угол меняется без пересоздания тел.
	await _wait_steps(lab, 30)
	experiment.set_angle_deg(30.0)
	await _wait_steps(lab, 3)
	experiment.start_run()
	for i in 700:
		await _wait_steps(lab, 1)
		if not experiment.is_running():
			break

	var theory := experiment.get_theoretical_acceleration()
	var measured := experiment.get_measured_acceleration()
	_check("incline_angle_change_finished", experiment.state == InclineExperiment.State.FINISHED,
		"state=%s" % experiment.get_state_name())
	_check("incline_angle_change_acceleration", absf(measured - theory) < theory * 0.10,
		"meas=%.3f theory=%.3f" % [measured, theory])

	_cleanup(lab)


func _test_replay() -> void:
	var lab := _make_lab()
	await _wait_steps(lab, 1)
	var experiment := _make_experiment(lab)

	experiment.start_run()
	for i in 700:
		await _wait_steps(lab, 1)
		if not experiment.is_running():
			break
	_check("replay_run_finished", experiment.state == InclineExperiment.State.FINISHED,
		"state=%s" % experiment.get_state_name())

	# Запись продолжается ещё несколько секунд после финиша.
	for i in 400:
		if not bool(experiment.get_replay_info().get("recording", false)):
			break
		await _wait_steps(lab, 1)

	var info := experiment.get_replay_info()
	_check("replay_recorded", bool(info.get("has_frames", false)),
		"count=%d" % int(info.get("count", 0)))

	var started := experiment.start_replay()
	_check("replay_started", started and experiment.is_replay_active(),
		"started=%s active=%s" % [started, experiment.is_replay_active()])
	_check("replay_info_active", bool(experiment.get_replay_info().get("active", false)))

	experiment.set_replay_frame(5)
	_check("replay_frame_set", int(experiment.get_replay_info().get("index", -1)) == 5,
		"index=%d" % int(experiment.get_replay_info().get("index", -1)))

	experiment.toggle_replay_playback()
	_check("replay_playing", experiment.is_replay_playing())
	experiment.advance_replay(0.05)
	_check("replay_advances", int(experiment.get_replay_info().get("index", 0)) >= 5,
		"index=%d" % int(experiment.get_replay_info().get("index", 0)))

	experiment.exit_replay()
	_check("replay_exited", not experiment.is_replay_active())
	_check("replay_block_reset",
		absf(experiment.block.position.x - experiment.get_start_x()) < 0.01,
		"x=%.4f" % experiment.block.position.x)

	_cleanup(lab)


func _wait_steps(lab: LabWorld, count: int) -> void:
	var target := lab.get_step_count() + count
	while lab.get_step_count() < target:
		await get_tree().physics_frame


func _make_lab() -> LabWorld:
	var lab := LabWorld.new()
	lab.name = "TestLab"
	add_child(lab)
	return lab


func _make_experiment(lab: LabWorld) -> InclineExperiment:
	var scene := load("res://scenes/lab/InclineExperiment.tscn") as PackedScene
	var experiment := scene.instantiate() as InclineExperiment
	lab.body_root.add_child(experiment)
	experiment.setup(lab)
	return experiment


func _cleanup(lab: LabWorld) -> void:
	remove_child(lab)
	lab.free()


func _static_box(size: Vector3) -> BodySpec:
	var spec := BodySpec.new()
	spec.body_type = LabBody.STATIC
	spec.box_size = size
	spec.auto_visual = false
	return spec


func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func _check(test_name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS %s" % test_name)
	else:
		_failed += 1
		print("FAIL %s  %s" % [test_name, detail])
