// Light of the street lamps, worked out instead of lit: one every 42 m, on the right, then on the left, over
// the edge of the road. Costs a few multiplications where forty real lights would cost the phone.
const vec3 LAMP_COLOUR = vec3(1.0, 0.66, 0.30);
const float LAMP_EVERY_M = 42.0;

float lamp_at(float along, float lateral, float up, float half_width, float which) {
	float side = mod(which, 2.0) < 0.5 ? 1.0 : -1.0;
	vec3 to = vec3(along - which * LAMP_EVERY_M, lateral - side * (half_width - 0.65), 6.2 - up);
	float d2 = dot(to, to);
	return 24.0 * max(to.z, 0.3) * 6.2 / (d2 * d2 * 0.02 + d2 * 6.0);
}

// along: metres from the top of the pass, lateral: metres right of the middle, up: metres above the road
float lamp_light(float along, float lateral, float up, float half_width) {
	float nearest = floor(along / LAMP_EVERY_M + 0.5);
	return lamp_at(along, lateral, up, half_width, nearest)
		+ lamp_at(along, lateral, up, half_width, nearest + (along > nearest * LAMP_EVERY_M ? 1.0 : -1.0));
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float soft_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
