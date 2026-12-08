extends Node

## Smoke-тест собранной сцены lab.tscn: узлы на месте, игрок стоит на полу,
## луч попадает в стенд, переход FPS ↔ WORK не залипает.

var _passed := 0
var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("\n=== LAB SCENE TESTS ===")
	var packed := load("res://scenes/lab.tscn") as PackedScene
	_check("scene_loads", packed != null)
	if packed == null:
		_finish()
		return

	var scene := packed.instantiate()
	add_child(scene)
	for i in 20:
		await get_tree().physics_frame

	var lab := scene.get_node_or_null("LabWorld") as LabWorld
	var shell := scene.get_node_or_null("LabShell") as LabShell
	var director := scene.get_node_or_null("CameraDirector") as CameraDirector
	var orbit := scene.get_node_or_null("OrbitRig") as OrbitRig
	_check("nodes_present", lab != null and shell != null and director != null and orbit != null)
	if lab == null or director == null:
		_finish()
		return

	# 4 предмета песочницы + брусок эксперимента + 3 образца на полке.
	_check("dynamic_count", lab.get_dynamic_body_count() == 8, "count=%d" % lab.get_dynamic_body_count())
	_check("physics_interpolation", bool(ProjectSettings.get_setting("physics/common/physics_interpolation", false)))
	_check("jolt_setting",
		String(ProjectSettings.get_setting("physics/3d/physics_engine", "")) == "Jolt Physics",
		String(ProjectSettings.get_setting("physics/3d/physics_engine", "")))
	_check("sim_steps", lab.get_step_count() > 0, "steps=%d" % lab.get_step_count())

	_check("debug_action", InputMap.has_action("toggle_debug"))
	_check("vsync_action", InputMap.has_action("toggle_vsync"))
	var monitor := shell.get_debug_monitor()
	_check("debug_monitor_present", monitor != null)
	_check("debug_monitor_hidden", not shell.is_debug_monitor_visible())
	if monitor != null:
		shell.toggle_debug_monitor()
		for i in 3:
			await get_tree().process_frame
		_check("debug_monitor_visible", shell.is_debug_monitor_visible())
		_check("debug_monitor_stats", not monitor.get_stats_text().is_empty())
		shell.toggle_debug_monitor()
		_check("debug_monitor_closed", not shell.is_debug_monitor_visible())

	var player := lab.body_root.get_node_or_null("Player") as FpsRig
	_check("player_present", player != null)
	if player != null:
		_check("player_stands", player.global_position.y > 0.7 and player.global_position.y < 1.2,
			"y=%.3f" % player.global_position.y)
		_check("player_floor", player.is_on_floor(), "y=%.3f" % player.global_position.y)
	_check("player_camera", player != null and player.camera.current)

	var ws := lab.body_root.get_node_or_null("Workstations/InclineStand") as Workstation
	_check("workstation_present", ws != null)
	if ws != null:
		var hit := lab.raycast(Vector3(0.0, 1.5, -1.6), Vector3(0.0, 0.9, -4.0))
		var found := Workstation.find_from_node(hit.get("collider") as Node) if hit.get("hit", false) else null
		_check("workstation_ray", found == ws)

		var experiment := ws.experiment
		_check("experiment_present", experiment != null)
		if experiment != null:
			_check("experiment_placed",
				experiment.position.is_equal_approx(Vector3(-0.62, 0.94, 0.06)),
				"pos=%s" % experiment.position)
			_check("experiment_default_angle", is_equal_approx(experiment.angle_deg, 20.0),
				"angle=%.1f" % experiment.angle_deg)
			_check("experiment_idle", experiment.state == InclineExperiment.State.IDLE,
				"state=%s" % experiment.get_state_name())

		director.enter_work(ws)
		for i in 40:
			await get_tree().physics_frame
		_check("work_entered", director.is_work())
		_check("work_camera", orbit.camera.current and player != null and not player.camera.current)
		_check("work_panel", shell.is_work_panel_visible())
		_check("work_panel_angle", is_equal_approx(shell.get_experiment_angle(), 20.0),
			"angle=%.1f" % shell.get_experiment_angle())

		if experiment != null:
			var slider := shell.get_experiment_angle_slider()
			var start_button := shell.get_experiment_start_button()
			var reset_button := shell.get_experiment_reset_button()

			slider.value = 30.0
			for i in 3:
				await get_tree().physics_frame
			_check("work_angle_applied", is_equal_approx(experiment.angle_deg, 30.0),
				"angle=%.1f" % experiment.angle_deg)

			start_button.pressed.emit()
			for i in 3:
				await get_tree().physics_frame
			_check("work_run_started", experiment.state == InclineExperiment.State.RUNNING,
				"state=%s" % experiment.get_state_name())
			_check("work_controls_locked", not slider.editable and start_button.disabled)

			for i in 400:
				await get_tree().physics_frame
				if experiment.state != InclineExperiment.State.RUNNING:
					break
			_check("work_run_finished", experiment.state == InclineExperiment.State.FINISHED,
				"state=%s" % experiment.get_state_name())
			_check("work_result_filled", not shell.get_experiment_result_text().is_empty())
			_check("work_status_filled", not shell.get_experiment_status_text().is_empty())
			var theory := experiment.get_theoretical_acceleration()
			var measured := experiment.get_measured_acceleration()
			_check("work_acceleration", absf(measured - theory) < theory * 0.10,
				"meas=%.3f theory=%.3f" % [measured, theory])
			_check("work_controls_unlocked", slider.editable and not start_button.disabled)

			# Запись заканчивается через несколько секунд после финиша; затем
			# проверяем просмотр: он должен поставить физику на паузу.
			for i in 400:
				await get_tree().physics_frame
				if not bool(experiment.get_replay_info().get("recording", false)):
					break
			_check("work_recording_done",
				not bool(experiment.get_replay_info().get("recording", true)))
			var replay_button := shell.get_replay_button()
			replay_button.pressed.emit()
			for i in 3:
				await get_tree().physics_frame
			_check("work_replay_started", experiment.is_replay_active(),
				"active=%s" % experiment.is_replay_active())
			_check("work_replay_pauses_sim", not lab.simulate)
			_check("work_replay_ui", shell.is_replay_box_visible())
			shell.get_replay_exit_button().pressed.emit()
			for i in 3:
				await get_tree().physics_frame
			_check("work_replay_exited", not experiment.is_replay_active())
			_check("work_replay_resumes_sim", lab.simulate)

			# R на стенде сбрасывает опыт, а не предметы в комнате.
			Input.action_press("reset")
			for i in 3:
				await get_tree().physics_frame
			Input.action_release("reset")
			_check("work_reset_key",
				experiment.state == InclineExperiment.State.IDLE
					and absf(experiment.block.position.x - experiment.get_start_x()) < 0.005,
				"state=%s x=%.4f" % [experiment.get_state_name(), experiment.block.position.x])
			_check("work_reset_controls", reset_button.disabled)

			# Кнопка сброса работает и во время измерения.
			start_button.pressed.emit()
			for i in 10:
				await get_tree().physics_frame
			_check("work_run_restarted", experiment.state == InclineExperiment.State.RUNNING,
				"state=%s" % experiment.get_state_name())
			reset_button.pressed.emit()
			for i in 2:
				await get_tree().physics_frame
			_check("work_reset_button", experiment.state == InclineExperiment.State.IDLE,
				"state=%s" % experiment.get_state_name())

		director.exit_work()
		for i in 40:
			await get_tree().physics_frame
		_check("work_exited", not director.is_work())
		_check("explore_camera", player != null and player.camera.current and not orbit.camera.current)
		_check("work_panel_hidden", not shell.is_work_panel_visible())

	remove_child(scene)
	scene.free()
	_finish()


func _finish() -> void:
	print("\nRESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(test_name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS %s" % test_name)
	else:
		_failed += 1
		print("FAIL %s  %s" % [test_name, detail])
