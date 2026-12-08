class_name FireControl
extends RefCounted
## Targeting-computer math shared by player and AI weapons. See docs/targeting.md.


## Solves where to fire an unguided projectile so it meets a constant-velocity target.
## Projectiles inherit the shooter's velocity, so the solve uses relative motion.
## Returns {} when there is no solution, else {dir, time, point}.
## Lead against an ACCELERATING target (point defense vs missiles, which always burn): the first
## time t where a round (inheriting the shooter's velocity) can reach P(t) = pos + vel t +
## 0.5 acc t^2, found by scanning g(t) = |P(t) - shooter(t)| - speed t for a sign change and
## bisecting (a fixed-point refinement diverges when the target closes faster than the round
## flies). {} if no intercept within max_time.
static func lead_accel(shooter_pos: Vector3, shooter_vel: Vector3, target_pos: Vector3, target_vel: Vector3, target_acc: Vector3, speed: float, max_time := 10.0) -> Dictionary:
	var rel_at := func(time: float) -> Vector3:
		return target_pos + target_vel * time + target_acc * (0.5 * time * time) - shooter_pos - shooter_vel * time
	var lo := 0.0
	var hi := -1.0
	var step := 0.1
	var time := step
	while time <= max_time:
		if (rel_at.call(time) as Vector3).length() - speed * time <= 0.0:
			hi = time
			break
		lo = time
		time += step
	if hi < 0.0:
		return {}
	for i in 18:
		var mid := (lo + hi) * 0.5
		if (rel_at.call(mid) as Vector3).length() - speed * mid <= 0.0:
			hi = mid
		else:
			lo = mid
	var rel: Vector3 = rel_at.call(hi)
	if rel.length_squared() < 0.0001:
		return {}
	return {"dir": rel.normalized(), "time": hi}


static func lead(shooter_pos: Vector3, shooter_vel: Vector3, target_pos: Vector3, target_vel: Vector3, speed: float) -> Dictionary:
	var rp := target_pos - shooter_pos
	var rv := target_vel - shooter_vel
	var a := rv.dot(rv) - speed * speed
	var b := 2.0 * rp.dot(rv)
	var c := rp.dot(rp)
	var t := -1.0
	if absf(a) < 0.0001:
		if absf(b) > 0.0001:
			t = -c / b
	else:
		var disc := b * b - 4.0 * a * c
		if disc < 0.0:
			return {}
		var s := sqrt(disc)
		var t1 := (-b - s) / (2.0 * a)
		var t2 := (-b + s) / (2.0 * a)
		if t1 > 0.0 and t2 > 0.0:
			t = minf(t1, t2)
		else:
			t = maxf(t1, t2)
	if t <= 0.0:
		return {}
	var rel_point := rp + rv * t
	return {"dir": rel_point.normalized(), "time": t, "point": target_pos + target_vel * t}


## Random direction inside a cone of `deg` degrees around `dir`.
static func spread(dir: Vector3, deg: float) -> Vector3:
	if deg <= 0.0:
		return dir
	var perp := perpendicular(dir).rotated(dir, Battle.rng.randf() * TAU)
	return dir.rotated(perp, deg_to_rad(deg) * sqrt(Battle.rng.randf()))


static func perpendicular(v: Vector3) -> Vector3:
	var p := v.cross(Vector3.UP)
	if p.length_squared() < 0.0001:
		p = v.cross(Vector3.RIGHT)
	return p.normalized()


## Basis whose -Z points along `dir`, using `up_hint` unless it is (nearly) parallel.
static func look_basis(dir: Vector3, up_hint: Vector3) -> Basis:
	var d := dir.normalized()
	var up := up_hint.normalized()
	if up.length_squared() < 0.5 or absf(d.dot(up)) > 0.98:
		up = Vector3.UP if absf(d.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	return Basis.looking_at(d, up)


static func random_unit() -> Vector3:
	var v := Vector3(Battle.rng.randf_range(-1, 1), Battle.rng.randf_range(-1, 1), Battle.rng.randf_range(-1, 1))
	while v.length_squared() < 0.01 or v.length_squared() > 1.0:
		v = Vector3(Battle.rng.randf_range(-1, 1), Battle.rng.randf_range(-1, 1), Battle.rng.randf_range(-1, 1))
	return v.normalized()


## Distance from point `p` to the segment a-b.
static func segment_point_distance(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.000001:
		return a.distance_to(p)
	var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return (a + ab * t).distance_to(p)
