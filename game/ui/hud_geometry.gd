class_name HudGeometry
extends RefCounted

# Map contract: X east, negative Z north. Heading grows clockwise.
static func heading_deg(pose: Transform3D) -> float:
	var forward: Vector3 = -pose.basis.z
	return fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)

static func tilt_deg(pose: Transform3D) -> float:
	return rad_to_deg(acos(clampf(pose.basis.y.normalized().dot(Vector3.UP), -1.0, 1.0)))

# Clip each schematic route segment to the map disk, including crossings
# whose two endpoints are outside. Coordinates are centered on the disk.
static func clip_segment(a: Vector2, b: Vector2, radius: float) -> PackedVector2Array:
	if not a.is_finite() or not b.is_finite() or not is_finite(radius) or radius <= 0.0:
		return PackedVector2Array()
	var direction: Vector2 = b - a
	var square: float = direction.length_squared()
	if square < 0.000001:
		return PackedVector2Array([a, b]) if a.length_squared() <= radius * radius else PackedVector2Array()
	var coefficient: float = 2.0 * a.dot(direction)
	var constant: float = a.length_squared() - radius * radius
	var discriminant: float = coefficient * coefficient - 4.0 * square * constant
	if discriminant < 0.0:
		return PackedVector2Array()
	var root: float = sqrt(discriminant)
	var first: float = maxf(0.0, (-coefficient - root) / (2.0 * square))
	var last: float = minf(1.0, (-coefficient + root) / (2.0 * square))
	if first > last:
		return PackedVector2Array()
	return PackedVector2Array([a + direction * first, a + direction * last])

static func cardinal(angle_deg: float) -> String:
	var names: Array[String] = ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
	return names[roundi(fposmod(angle_deg, 360.0) / 45.0) % names.size()]
