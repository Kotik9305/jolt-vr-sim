class_name ForceModel
extends RefCounted

## Силы, действующие на брусок на наклонной плоскости. Модель не зависит от
## сцены: ей достаточно угла, массы и коэффициента трения. Векторы задаются в
## мировых координатах, чтобы ForceVisual мог рисовать стрелки без
## дополнительных преобразований.

const GRAVITY := PhysicsConstants.G


static func compute(angle_deg: float, mass: float, mu: float, board_basis: Basis) -> Dictionary:
	var rad := deg_to_rad(angle_deg)
	var safe_mass := maxf(mass, 0.001)
	var weight_value := safe_mass * GRAVITY
	var normal_value := weight_value * cos(rad)
	var slope_value := weight_value * sin(rad)
	var friction_value := minf(slope_value, clampf(mu, 0.0, 2.0) * normal_value)

	var normal_dir := (board_basis * Vector3.UP).normalized()
	var up_slope := (board_basis * Vector3.RIGHT).normalized()
	var down_slope := -up_slope
	var weight_vec := Vector3(0.0, -weight_value, 0.0)
	var normal_vec := normal_dir * normal_value
	var friction_vec := up_slope * friction_value
	# Если μ настолько велико, что тело не может тронуться, результирующая
	# вдоль доски равна нулю: показывать «отрицательное ускорение» бессмысленно.
	var net_down := maxf(slope_value - friction_value, 0.0)
	var free_net_vec := down_slope * net_down
	var free_net_value := net_down
	var acceleration := free_net_value / safe_mass

	return {
		"valid": true,
		"angle_deg": angle_deg,
		"mass": safe_mass,
		"mu": mu,
		"weight_vec": weight_vec,
		"normal_vec": normal_vec,
		"friction_vec": friction_vec,
		"net_free_vec": free_net_vec,
		"net_free": free_net_value,
		"weight": weight_value,
		"normal": normal_value,
		"friction": friction_value,
		"slope": slope_value,
		"acceleration": acceleration,
		"normal_dir": normal_dir,
		"up_slope": up_slope,
	}


## Базис доски в мировой системе. Отдельный метод нужен тестам и стенду,
## который не хочет зависеть от внутреннего узла эксперимента.
static func board_basis(angle_deg: float) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(angle_deg))


static func format_screen_lines(snapshot: Dictionary) -> String:
	if snapshot.is_empty():
		return "нет данных"
	return "m %.1f кг   α %.0f°   μ %.2f\nmg %.1f Н\nN %.1f Н\nFтр %.1f Н\nF %.1f Н\na %.2f м/с²" % [
		snapshot.get("mass", 0.0),
		snapshot.get("angle_deg", 0.0),
		snapshot.get("mu", 0.0),
		snapshot.get("weight", 0.0),
		snapshot.get("normal", 0.0),
		snapshot.get("friction", 0.0),
		snapshot.get("net_free", 0.0),
		snapshot.get("acceleration", 0.0),
	]


static func format_summary(snapshot: Dictionary) -> String:
	if snapshot.is_empty():
		return ""
	return "mg %.1f Н · N %.1f Н · Fтр %.1f Н · F %.1f Н" % [
		snapshot.get("weight", 0.0),
		snapshot.get("normal", 0.0),
		snapshot.get("friction", 0.0),
		snapshot.get("net_free", 0.0),
	]
