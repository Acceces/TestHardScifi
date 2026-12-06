// Hull plating for ship model parts (ShipModelBuilder, docs/visual_style.md).
// Triplanar panel grid in the part's own coordinates, so seams stick to the ship:
// staggered plates with dark seam lines, per-plate tone/roughness variation, some plates
// split into smaller access panels, and a faint grime gradient. hazard > 0 paints diagonal
// warning stripes in stripe_color instead.
shader_type spatial;

uniform vec3 albedo : source_color = vec3(0.75, 0.75, 0.74);
uniform vec3 stripe_color : source_color = vec3(0.95, 0.42, 0.1);
uniform float cell = 1.8;        // plate size, metres
uniform float seam = 0.025;      // seam width as a fraction of a plate
uniform float tone = 0.11;       // per-plate brightness variation
uniform float roughness_base = 0.72;
uniform float metallic_base = 0.3;
uniform float hazard = 0.0;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// Distance-to-edge of a plate grid; returns (seam mask 0..1, plate id hash).
vec2 plates(vec2 uv, float size, float plane) {
	vec2 g = uv / size;
	float row = floor(g.y);
	g.x += hash(vec3(row, plane, 7.0)) > 0.5 ? 0.5 : 0.0;
	vec2 id = floor(g);
	vec2 f = fract(g);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	return vec2(smoothstep(0.0, seam, edge), hash(vec3(id, plane)));
}

void fragment() {
	vec3 n = abs(normalize(ln));
	vec2 uv;
	float plane;
	if (n.x >= n.y && n.x >= n.z) { uv = lp.zy; plane = 1.0; }
	else if (n.y >= n.z) { uv = lp.xz; plane = 2.0; }
	else { uv = lp.xy; plane = 3.0; }

	if (hazard > 0.0) {
		float s = step(0.5, fract((uv.x + uv.y) * 1.6));
		vec3 dark = vec3(0.06, 0.06, 0.065);
		ALBEDO = mix(dark, stripe_color, s);
		ROUGHNESS = 0.6;
		METALLIC = 0.1;
	} else {
		vec2 big = plates(uv, cell, plane);
		// Some plates are split into four access panels with thinner seams.
		vec2 small = plates(uv + 0.37, cell * 0.5, plane + 10.0);
		float split = step(0.62, big.y);
		float seams = big.x * mix(1.0, mix(0.75, 1.0, small.x), split);
		float t = (big.y - 0.5) * 2.0 * tone + (small.y - 0.5) * tone * 0.6 * split;
		// Faint grime toward the lower side of each part.
		float grime = clamp(0.5 - lp.y * 0.08, 0.0, 1.0) * 0.06;
		ALBEDO = albedo * (1.0 + t - grime) * mix(0.62, 1.0, seams);
		ROUGHNESS = clamp(roughness_base + (big.y - 0.5) * 0.25 + (1.0 - seams) * 0.15, 0.0, 1.0);
		METALLIC = metallic_base;
	}
}
