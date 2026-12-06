// Attitude-thruster (RCS) cold-gas jet on a cone mesh (Ship._build_rcs, docs/visual_style.md).
// Alpha-blended white wisp (cold gas scatters light, it doesn't glow; additive jets bloomed
// over the sunlit hull). Densest at the nozzle (mesh bottom, y = -0.5), fading along the jet and toward
// the silhouette edges so the cone reads as a soft puff of gas, not a solid shape.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 color : source_color = vec3(0.85, 0.9, 1.0);
uniform float energy = 1.6;      // brightness of the gas (kept <= 1 so it never blooms)
uniform float opacity = 0.6;
uniform float intensity = 1.0;

varying float along;
varying float end_on;

void vertex() {
	along = clamp(0.5 - VERTEX.y, 0.0, 1.0);   // 1 at the nozzle, 0 at the far end
	// How directly the jet points at / away from the camera: seen end-on, the cone's surfaces
	// stack up, so it is dimmed there to stay a soft puff instead of a blown-out blob.
	vec3 axis_v = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	end_on = abs(axis_v.z);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = pow(facing, 1.8);
	float fade = pow(along, 1.6);
	float dim = 1.0 - 0.75 * smoothstep(0.5, 0.95, end_on);
	ALBEDO = color * min(energy, 1.0);
	ALPHA = clamp(opacity * intensity * edge * fade * dim, 0.0, 1.0);
}
