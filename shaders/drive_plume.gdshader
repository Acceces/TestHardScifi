shader_type spatial;
// Soft volumetric drive plume on an open, widening cone (CylinderMesh, height 1, +Y away
// from the nozzle). Bright saturated core at the nozzle, fading into a long, wide, lavender
// haze; edges fall off with view angle so it reads as glowing gas, not geometry. Seen from in
// front of the ship (plume pointing away from the camera) the whole cone is edge-on and used to
// vanish, so a front-view term keeps the gas column glowing there (2026-12-06). Not applied from
// behind, where it would wash over the ship in the chase camera.
// See docs/visual_style.md ("Drive plumes").
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 core_color : source_color = vec3(0.45, 0.85, 1.0);
uniform vec3 haze_color : source_color = vec3(0.55, 0.5, 1.0);
// 0..1: drive throttle (with flicker). Scales brightness.
uniform float intensity = 1.0;
uniform float energy = 3.0;

varying float along;  // 0 at the nozzle, 1 at the far end
varying float front;  // 1 when the plume points straight away from the camera

void vertex() {
	along = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	vec3 axis_v = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	front = clamp(-axis_v.z, 0.0, 1.0);
}

void fragment() {
	// Edge softness: faces seen side-on are opaque-ish, grazing faces vanish.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Looking down the plume from the front there is a long column of gas along the line of
	// sight, so it glows even where the surface is edge-on.
	float soft = max(pow(facing, 2.0), smoothstep(0.35, 0.95, front) * 0.75);
	// Hot core near the nozzle, broad haze down the length, everything fades at the tip.
	float core = exp(-along * 9.0) * pow(facing, 4.0) * 1.7;
	float haze = pow(1.0 - along, 1.6) * soft;
	vec3 col = mix(core_color, haze_color, smoothstep(0.0, 0.35, along));
	vec3 light = (col * haze + core_color * core) * energy * intensity;
	ALBEDO = light;
	ALPHA = clamp(haze + core, 0.0, 1.0);
}
