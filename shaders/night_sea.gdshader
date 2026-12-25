shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;

// Dark water with the moon broken up on it. Shares the direction of the moon with the sky.
uniform vec3 moon_dir = vec3(-0.43, 0.67, 0.61);

varying vec3 world;

float ripple(vec2 p) {
	return sin(p.x * 0.31 + TIME * 0.7) * sin(p.y * 0.23 - TIME * 0.5) + 0.6 * sin(p.x * 0.83 - p.y * 0.61 + TIME * 1.3) + 0.4 * sin(p.y * 1.9 + p.x * 1.3 - TIME * 1.9);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 to = world - CAMERA_POSITION_WORLD;
	float far = length(to);
	vec3 d = to / far;
	float calm = 1.0 / (1.0 + far * 0.004);
	vec2 p = world.xz;
	vec3 n = normalize(vec3(ripple(p) * 0.10, 1.0, ripple(p.yx + 17.0) * 0.10));
	vec3 r = reflect(d, n);
	float shine = pow(max(dot(normalize(vec3(r.x, abs(r.y), r.z)), normalize(moon_dir)), 0.0), 38.0);
	vec3 col = mix(vec3(0.006, 0.012, 0.030), vec3(0.030, 0.045, 0.100), clamp(far / 1800.0, 0.0, 1.0));
	col += vec3(0.62, 0.72, 0.95) * shine * (0.55 + 0.45 * calm);
	col += vec3(0.05, 0.07, 0.11) * smoothstep(1.35, 1.8, ripple(p * 0.6)) * calm;
	ALBEDO = col;
}
