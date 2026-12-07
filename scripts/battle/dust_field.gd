class_name DustField
extends MultiMeshInstance3D
## World-fixed dust motes that wrap around the player in a box. They don't move, so
## when the ship moves you see them stream past — the main cue for speed besides stars.

var follow: Node3D
var count := 700
var extent := 160.0
var _points: PackedVector3Array = []


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 0.7, 0.72, 0.25)
	mat.albedo_texture = Fx.dot_texture()
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = count
	multimesh = mm
	for i in count:
		_points.append(Vector3(Fx.vrand_range(-extent, extent), Fx.vrand_range(-extent, extent), Fx.vrand_range(-extent, extent)))


func update_dust() -> void:
	if follow == null:
		return
	var c := follow.global_position
	var size := extent * 2.0
	for i in count:
		var rel := _points[i] - c
		rel.x = fposmod(rel.x + extent, size) - extent
		rel.y = fposmod(rel.y + extent, size) - extent
		rel.z = fposmod(rel.z + extent, size) - extent
		var s := 0.5 + float(i % 7) * 0.15
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), c + rel))
