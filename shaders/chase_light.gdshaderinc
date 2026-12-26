// The headlights of the car behind on this one. The real spotlight only gives a dull grey on dark paint; this is what
// tells how close they are: hardly there at ten car lengths, blinding at one.
uniform vec3 beam_at = vec3(0.0);
uniform vec3 beam_to = vec3(0.0, 0.0, -1.0);
uniform float beam = 0.0;

const vec3 BEAM_COLOUR = vec3(1.0, 0.95, 0.84);

// x: light on the surface, y: glint in the paint. All directions in world space.
vec2 chase_light(vec3 world, vec3 n, vec3 to_eye) {
	vec3 ray = world - beam_at;
	float d = max(length(ray), 0.1);
	ray /= d;
	float reach = beam * smoothstep(0.72, 0.95, dot(ray, beam_to)) / (1.0 + d * d * 0.028);
	return reach * vec2(max(dot(n, -ray), 0.0), pow(max(dot(reflect(ray, n), to_eye), 0.0), 14.0));
}
