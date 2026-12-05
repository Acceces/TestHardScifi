shader_type sky;
// Procedural starfield computed per pixel from view direction, so it stays crisp even
// through the battle camera's very narrow (telephoto) field of view.

uniform vec3 tint = vec3(0.85, 0.9, 1.0);
uniform float band_strength = 0.02;
// Sun disc: angular radius in radians (~0.12 deg, about right for the asteroid belt).
uniform float sun_radius = 0.0021;
uniform float sun_energy = 40.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453123);
}

vec3 star_layer(vec3 dir, float scale, float density, float size) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	float h = hash13(cell);
	if (h > density) {
		return vec3(0.0);
	}
	vec3 off = hash33(cell + 17.0) * 0.6 + 0.2;
	vec3 star_dir = normalize(cell + off);
	float d = length(dir - star_dir) * scale;
	float b = hash13(cell + 3.7);
	float temp = hash13(cell + 9.1);
	vec3 col = mix(vec3(1.0, 0.92, 0.85), vec3(0.88, 0.92, 1.0), temp);
	return col * smoothstep(size, 0.0, d) * (0.15 + b * b * 1.1);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 s = star_layer(d, 220.0, 0.012, 0.06);
	s += star_layer(d, 700.0, 0.006, 0.09);
	s += star_layer(d, 2000.0, 0.004, 0.14);
	// faint galactic band for large-scale orientation
	float band = exp(-pow(dot(d, normalize(vec3(0.3, 1.0, 0.2))) * 3.5, 2.0));
	vec3 neb = vec3(0.4, 0.4, 0.42) * band * band_strength;
	vec3 col = s * tint + neb;
	if (LIGHT0_ENABLED) {
		// A hard disc with a thin limb falloff, bright enough to bloom; LensFlares adds the rest.
		float ang = acos(clamp(dot(d, LIGHT0_DIRECTION), -1.0, 1.0));
		float disc = 1.0 - smoothstep(sun_radius * 0.85, sun_radius, ang);
		float halo = exp(-ang / (sun_radius * 3.0)) * 0.15;
		col += LIGHT0_COLOR * (disc * sun_energy + halo * sun_energy * 0.1);
	}
	COLOR = col;
}
