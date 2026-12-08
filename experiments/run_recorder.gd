class_name RunRecorder
extends RefCounted

## Покадровая запись одного прогона. Хранит только позу тела: этого
## достаточно, чтобы воспроизвести падение в лоток и рассмотреть движение по
## кадрам. Запись идёт с частотой физики, поэтому 6 секунд прогона — примерно
## 360 кадров, а не видеопоток.

const MAX_SECONDS := 8.0
const MAX_FRAMES := 600

var _times := PackedFloat64Array()
var _transforms: Array[Transform3D] = []


func clear() -> void:
	_times.clear()
	_transforms.clear()


func start(t: float, xform: Transform3D) -> void:
	clear()
	_append(t, xform)


func capture(t: float, xform: Transform3D) -> void:
	if not _times.is_empty() and t <= _times[_times.size() - 1] + 0.00001:
		return
	if t > MAX_SECONDS or _times.size() >= MAX_FRAMES:
		return
	_append(t, xform)


func _append(t: float, xform: Transform3D) -> void:
	_times.append(t)
	_transforms.append(xform)


func has_frames() -> bool:
	return _times.size() > 0


func frame_count() -> int:
	return _times.size()


func get_duration() -> float:
	if _times.is_empty():
		return 0.0
	return _times[_times.size() - 1]


func get_time(index: int) -> float:
	if _times.is_empty():
		return 0.0
	return _times[clampi(index, 0, _times.size() - 1)]


func get_transform(index: int) -> Transform3D:
	if _transforms.is_empty():
		return Transform3D.IDENTITY
	return _transforms[clampi(index, 0, _transforms.size() - 1)]


## Кадр, который соответствует моменту времени. Возвращает пару
## (индекс, alpha) для плавного воспроизведения между физическими кадрами.
func sample_at(time: float) -> Dictionary:
	var count := _times.size()
	if count == 0:
		return {"index": 0, "alpha": 0.0, "transform": Transform3D.IDENTITY}
	if count == 1 or time <= _times[0]:
		return {"index": 0, "alpha": 0.0, "transform": _transforms[0]}
	if time >= _times[count - 1]:
		return {"index": count - 1, "alpha": 0.0, "transform": _transforms[count - 1]}

	var low := 0
	var high := count - 1
	while low + 1 < high:
		var mid := (low + high) / 2
		if _times[mid] <= time:
			low = mid
		else:
			high = mid
	var span := _times[high] - _times[low]
	var alpha := 0.0 if span <= 0.000001 else (time - _times[low]) / span
	return {
		"index": low,
		"alpha": alpha,
		"transform": _transforms[low].interpolate_with(_transforms[high], alpha),
	}
