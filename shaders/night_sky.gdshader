shader_type sky;

// Stars, a moon and three rows of mountains. Nothing moves, so the sky is drawn from the direction alone.
uniform vec3 moon_dir = vec3(-0.43, 0.67, 0.61);
uniform vec4 zenith : source_color = vec4(0.008, 0.013, 0.040, 1.0);
uniform vec4 horizon : source_color = vec4(0.075, 0.095, 0.200, 1.0);
uniform vec4 town_glow : source_color = vec4(0.30, 0.17, 0.09, 1.0);
uniform float ridge_seed = 1.0;

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float wave(float a, float seed) {
	// Whole numbers of waves around the horizon, so there is no seam.
	return sin(a * 3.0 + seed) * 0.42 + sin(a * 7.0 + seed * 2.3) * 0.25 + sin(a * 16.0 + seed * 4.1) * 0.13
		+ sin(a * 37.0 + seed * 7.7) * 0.055 + sin(a * 83.0 + seed * 3.3) * 0.022;
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon.rgb, zenith.rgb, 1.0 - exp(-up * 4.2));
	col += town_glow.rgb * exp(-up * 9.0) * 0.55;

	// Stars: one per cell of a cube grid at most
	vec3 cell = d * 95.0;
	vec3 id = floor(cell);
	float lucky = hash31(id);
	if (lucky > 0.984) {
		vec3 spot = vec3(hash31(id + 1.0), hash31(id + 2.0), hash31(id + 3.0)) * 0.6 + 0.2;
		float near = length(fract(cell) - spot);
		float bright = pow((lucky - 0.984) / 0.016, 3.0) * 1.3 + 0.25;
		col += mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.88, 0.72), hash31(id + 4.0)) * bright * smoothstep(0.20, 0.0, near) * smoothstep(0.03, 0.25, up);
	}
	float cloud = sin(d.x * 5.0 + d.z * 3.0) * sin(d.z * 7.0 - d.x * 2.0 + d.y * 9.0);
	col += vec3(0.020, 0.025, 0.045) * smoothstep(0.1, 0.9, cloud) * exp(-up * 1.8);

	float to_moon = dot(d, normalize(moon_dir));
	col += vec3(0.95, 0.96, 0.88) * smoothstep(0.99955, 0.99970, to_moon) * 1.5;
	col += vec3(0.30, 0.38, 0.62) * (pow(max(to_moon, 0.0), 420.0) * 0.55 + pow(max(to_moon, 0.0), 24.0) * 0.16);

	float a = atan(d.x, d.z);
	float tilt = d.y / max(length(d.xz), 0.001);
	for (int i = 0; i < 3; i++) {
		float n = float(i);
		float ridge = 0.150 - n * 0.045 + wave(a, ridge_seed * 5.0 + n * 2.7) * (0.085 - n * 0.018);
		vec3 rock = mix(vec3(0.040, 0.055, 0.120), vec3(0.010, 0.014, 0.034), n * 0.5);
		col = mix(col, rock, smoothstep(ridge + 0.0025, ridge - 0.0025, tilt));
	}
	COLOR = col;
}
