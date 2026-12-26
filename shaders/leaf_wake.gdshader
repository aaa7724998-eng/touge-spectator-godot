shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled;

// Leaves whirled up behind a car. Every one tumbles its own way; the headlights of the car behind catch them.
uniform vec4 leaf : source_color = vec4(0.6, 0.2, 0.05, 1.0);

varying flat vec3 tint;

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5453);
}

void vertex() {
	float id = float(INSTANCE_ID);
	float t = INSTANCE_CUSTOM.y * (9.0 + 9.0 * hash(id)) + hash(id + 3.0) * 6.28;
	float s = t * 0.73 + hash(id + 5.0) * 6.28;
	mat3 roll = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(t), sin(t)), vec3(0.0, -sin(t), cos(t)));
	mat3 turn = mat3(vec3(cos(s), 0.0, -sin(s)), vec3(0.0, 1.0, 0.0), vec3(sin(s), 0.0, cos(s)));
	VERTEX = turn * roll * VERTEX;
	NORMAL = turn * roll * NORMAL;
	tint = leaf.rgb * (0.6 + 0.9 * hash(id + 11.0));
}

void fragment() {
	vec2 p = UV - 0.5;
	if (abs(p.x) * 1.5 + abs(p.y) > 0.5) {
		discard;
	}
	ALBEDO = tint;
	ROUGHNESS = 0.9;
	EMISSION = tint * 0.40;
}
