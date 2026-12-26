shader_type sky;

// Stars, a moon and three rows of mountains. Nothing moves, so the sky is drawn from the direction alone.
uniform vec3 moon_dir = vec3(-0.43, 0.67, 0.61);
uniform vec4 zenith : source_color = vec4(0.030, 0.052, 0.150, 1.0);
uniform vec4 horizon : source_color = vec4(0.150, 0.200, 0.400, 1.0);
uniform vec4 town_glow : source_color = vec4(0.42, 0.24, 0.13, 1.0);
uniform float ridge_seed = 1.0;
uniform vec3 peak = vec3(0.0, 0.0, 1.0);   // the mountain of this pass: direction, height, width
uniform float jag = 0.0;                   // rock towers instead of ridges
uniform float town = 0.5;                  // lights in the valley
uniform float snow = 0.0;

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
	col += vec3(0.95, 0.96, 0.88) * smoothstep(0.99900, 0.99925, to_moon) * (0.80 + 0.20 * sin(d.x * 160.0) * sin(d.y * 130.0 + 1.0)) * 1.6;
	col += vec3(0.30, 0.38, 0.62) * (pow(max(to_moon, 0.0), 420.0) * 0.55 + pow(max(to_moon, 0.0), 24.0) * 0.16);

	float a = atan(d.x, d.z);
	float tilt = d.y / max(length(d.xz), 0.001);
	for (int i = 0; i < 3; i++) {
		float n = float(i);
		float ridge = 0.150 - n * 0.045 + wave(a, ridge_seed * 5.0 + n * 2.7) * (0.085 - n * 0.018);
		ridge += jag * (abs(fract(a * 5.1 + n * 0.37) - 0.5) * 0.10 + abs(fract(a * 12.7 + n * 0.21) - 0.5) * 0.06) * (1.0 - n * 0.3);
		float from_peak = 9.0;
		if (i == 0) {
			// One mountain stands out: straight flanks that flatten towards the foot, a crater rim on top.
			from_peak = abs(mod(a - peak.x + PI, TAU) - PI) / peak.z;
			float cone = 0.10 + peak.y * exp(-from_peak * 1.9) - 0.030 * smoothstep(0.10, 0.0, from_peak);
			ridge = max(ridge, cone + 0.004 * sin(a * 61.0));
		}
		vec3 rock = mix(vec3(0.070, 0.098, 0.215), vec3(0.016, 0.024, 0.060), n * 0.5);
		rock *= 0.55 + 0.75 * smoothstep(ridge - 0.22, ridge, tilt);     // haze lies in the valleys, moonlight on the crests
		if (i == 0) {
			float line = peak.y * 0.72 + 0.03 * sin(a * 47.0) + 0.02 * sin(a * 113.0);
			rock = mix(rock, vec3(0.30, 0.37, 0.56), snow * smoothstep(line - 0.015, line + 0.03, tilt) * step(from_peak, 1.0));
		}
		col = mix(col, rock, smoothstep(ridge + 0.0025, ridge - 0.0025, tilt));
	}
	// The towns down in the plain: streets of small lights below the horizon, thinning out towards the mountains.
	if (town > 0.0 && tilt < 0.045 && tilt > -0.30) {
		vec2 street = vec2(a * 150.0, tilt * 260.0 * (1.0 + 1.6 * abs(tilt)));
		vec2 house = floor(street);
		float lit = hash31(vec3(house, 7.0));
		float blocks = sin(a * 11.0 + ridge_seed + tilt * 40.0) * sin(a * 5.0 - tilt * 71.0 + ridge_seed * 2.0) + 0.35 * sin(a * 31.0 + tilt * 90.0);
		float district = smoothstep(0.0, 0.85, blocks) + 0.05;
		district *= 0.35 + 0.65 * smoothstep(-0.20, -0.02, tilt);
		float near = length(fract(street) - vec2(hash31(vec3(house, 3.0)), hash31(vec3(house, 5.0))) * 0.6 - 0.2);
		float here = step(1.0 - 0.62 * district * town, lit) * smoothstep(0.045, 0.0, tilt) * smoothstep(-0.30, -0.12, tilt);
		col += mix(vec3(1.0, 0.58, 0.24), vec3(0.85, 0.92, 1.0), step(0.72, hash31(vec3(house, 11.0)))) * smoothstep(0.24, 0.04, near) * here * 0.95;
		col += town_glow.rgb * district * town * smoothstep(0.045, -0.03, tilt) * 0.20;
	}
	COLOR = col;
}
