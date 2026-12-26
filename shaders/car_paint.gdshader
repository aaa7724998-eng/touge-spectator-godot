shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "chase_light.gdshaderinc"

// Car paint at night: a dark sky, the glow of the horizon and the street lamps lie on it. The gaps around doors
// and bonnet are drawn, so they cost no triangles.
uniform vec4 paint : source_color = vec4(0.95, 0.96, 0.98, 1.0);
uniform vec4 second : source_color = vec4(0.05, 0.05, 0.06, 1.0);
uniform float split_y = -9.0;           // the second colour starts below this height
uniform vec4 door = vec4(0.0);          // z front, z rear, y low, y high
uniform float back_door = -9.0;         // z of the rear edge of a rear door
uniform vec4 bonnet = vec4(0.0);        // half width, z front, z rear, z of the boot lid
uniform vec2 bumper = vec2(-9.0);       // top edge of the front and the rear bumper
uniform float lamp = 0.0;               // street lamp above the car: how bright
uniform float shine : hint_range(0.0, 1.0) = 0.85;

varying vec3 place;
varying vec3 shape_normal;

void vertex() {
	place = VERTEX;
	shape_normal = NORMAL;
}

float line(float d) {
	float soft = fwidth(d) + 0.0005;
	return (1.0 - smoothstep(0.004, 0.004 + soft, abs(d))) * clamp(0.012 / soft, 0.0, 1.0);
}

float inside(float x, float from, float to) {
	return step(from, x) * step(x, to);
}

void fragment() {
	vec3 colour = mix(second.rgb, paint.rgb, smoothstep(split_y - 0.002, split_y + 0.002, place.y));
	float upright = step(abs(shape_normal.y), 0.6) * step(0.5, abs(shape_normal.x));
	float gap = (line(place.z - door.x) + line(place.z - door.y) + line(place.z - back_door)) * inside(place.y, door.z, door.w);
	gap += line(place.y - door.z) * inside(place.z, door.x, max(door.y, back_door));
	gap *= upright;
	float flat_top = step(0.6, shape_normal.y) * step(place.y, door.w + 0.16);
	gap += (line(abs(place.x) - bonnet.x) * inside(place.z, bonnet.y, bonnet.z) + line(place.z - bonnet.z) * step(abs(place.x), bonnet.x)) * flat_top;
	gap += line(place.z - bonnet.w) * flat_top * step(abs(place.x), bonnet.x);
	gap += line(place.y - (place.z < 0.0 ? bumper.x : bumper.y)) * step(0.55, abs(shape_normal.z));
	colour = mix(colour, vec3(0.012), clamp(gap, 0.0, 1.0) * 0.9);

	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	float horizon = exp(-abs(mirrored.y - 0.06) * 7.0);
	vec3 seen = mix(vec3(0.010, 0.013, 0.028), vec3(0.16, 0.22, 0.42), smoothstep(-0.1, 0.9, mirrored.y));
	seen += vec3(0.62, 0.50, 0.42) * horizon * step(0.0, mirrored.y + 0.05);
	// Street lamps slide over the car as it drives.
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lamps = smoothstep(0.90, 1.0, sin((world.x + world.z) * 0.15 + mirrored.z * 2.2 + mirrored.x * 1.4)) * smoothstep(0.35, 0.8, mirrored.y);
	seen += vec3(1.0, 0.72, 0.36) * lamps * 0.8;
	float fresnel = 0.05 + 0.60 * pow(1.0 - facing, 4.0);

	vec3 n_world = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec2 chased = chase_light(world, n_world, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);

	ALBEDO = colour * 0.80;
	ROUGHNESS = 0.42;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	EMISSION = seen * fresnel * shine + colour * vec3(0.030, 0.036, 0.055)
		+ colour * vec3(1.0, 0.70, 0.36) * lamp * (0.25 + 0.75 * clamp(n_world.y, 0.0, 1.0))
		+ BEAM_COLOUR * ((colour * 0.8 + 0.14) * chased.x * 1.7 + chased.y * 1.5);
}
