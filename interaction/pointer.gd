class_name Pointer
extends RefCounted

## Луч взаимодействия. Один и тот же тип используют мышь, палец и VR-рука:
## GrabController и подсказки не знают, чем именно навели.

var origin := Vector3.ZERO
var direction := Vector3.FORWARD
var reach := 3.2
## Тела, которые луч не должен задевать (например, капсула игрока).
var exclude_rids: Array[RID] = []


## Обновить луч из камеры. screen >= 0 — луч через курсор (режим стенда),
## иначе — из центра экрана (прицел FPS).
func update_from_camera(camera: Camera3D, p_reach: float, screen: Vector2 = Vector2(-1.0, -1.0)) -> void:
	reach = p_reach
	if camera == null:
		return
	if screen.x >= 0.0 and camera.is_inside_tree():
		origin = camera.project_ray_origin(screen)
		direction = camera.project_ray_normal(screen).normalized()
	else:
		origin = camera.global_position
		direction = -camera.global_transform.basis.z.normalized()


func point_at(distance: float) -> Vector3:
	return origin + direction * distance


func ray(lab: LabWorld, distance: float = -1.0) -> Dictionary:
	var length := reach if distance < 0.0 else distance
	return lab.raycast(origin, point_at(length), 0xFFFFFFFF, exclude_rids)
