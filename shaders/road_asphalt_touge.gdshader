shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "street_lamps.gdshaderinc"

// UV: across the road 0..1, metres from the top / 6. COLOR: drain left, drain right, width / 20, curvature.
uniform vec4 asphalt_dark : source_color = vec4(0.115, 0.120, 0.135, 1.0);
uniform vec4 asphalt_light : source_color = vec4(0.200, 0.205, 0.220, 1.0);
uniform vec4 center_line_color : source_color = vec4(0.80, 0.53, 0.10, 1.0);
uniform vec4 edge_line_color : source_color = vec4(0.66, 0.68, 0.70, 1.0);
uniform vec4 gutter_color : source_color = vec4(0.36, 0.38, 0.41, 1.0);
uniform float leaves = 0.0;                       // fallen leaves along the edges
uniform vec4 leaf_color : source_color = vec4(0.60, 0.20, 0.05, 1.0);

void fragment() {
	float u = UV.x;
	float along = UV.y * 6.0;
	float width = max(COLOR.b * 20.0, 4.0);
	float lateral = (u - 0.5) * width;
	vec2 metres = vec2(lateral, along);
	float bend = clamp((COLOR.a - 0.502) * 10.0, -1.0, 1.0);

	// Two worn lanes, old patches, stones that catch the light
	float wear = exp(-pow((abs(u - 0.5) - 0.23) * 9.0, 2.0));
	float blotch = soft_noise(metres * vec2(0.55, 0.16));
	float grain = soft_noise(metres * 9.0);
	vec3 col = mix(asphalt_dark.rgb, asphalt_light.rgb, clamp(wear * 0.35 + blotch * 0.55 + (grain - 0.5) * 0.30, 0.0, 1.0));
	vec2 slab = floor(vec2(u * 2.0, along / 11.0));
	float patched = step(0.86, hash21(slab + 3.7)) * step(0.06, fract(along / 11.0)) * step(0.05, fract(u * 2.0)) * step(fract(u * 2.0), 0.95);
	col = mix(col, asphalt_dark.rgb * 0.72, patched * 0.75);
	// A crack that wanders along the lanes
	float crack = abs(lateral - 1.4 - (soft_noise(vec2(along * 0.35, 1.0)) - 0.5) * 2.2);
	col *= 1.0 - 0.55 * (1.0 - smoothstep(0.012, 0.030, crack)) * step(0.55, soft_noise(vec2(along * 0.05, 7.0)));
	// Black lines where people slide: outside on the way in, over to the inside at the apex
	float tight = smoothstep(0.12, 0.45, abs(bend));
	float track_a = abs(lateral - (soft_noise(vec2(along * 0.045, 11.0)) - 0.5) * width * 0.62);
	float track_b = abs(lateral + 1.2 - (soft_noise(vec2(along * 0.060, 23.0)) - 0.5) * width * 0.62);
	float rubber = (1.0 - smoothstep(0.06, 0.13, track_a)) + (1.0 - smoothstep(0.06, 0.12, track_b)) * 0.8;
	col *= 1.0 - clamp(rubber, 0.0, 1.0) * tight * 0.70 * (0.7 + 0.3 * grain);

	// Paint, worn thin by the tires
	float chipped = 0.72 + 0.28 * smoothstep(0.25, 0.55, soft_noise(metres * 5.0));
	float aa = fwidth(lateral);
	float centre = (1.0 - smoothstep(0.075, 0.075 + aa, abs(lateral))) * chipped;
	col = mix(col, center_line_color.rgb, centre);
	float edge = (1.0 - smoothstep(0.075, 0.075 + aa, abs(abs(lateral) - width * 0.415))) * chipped;
	col = mix(col, edge_line_color.rgb, edge);
	float paint = max(centre, edge);

	// Drain covers
	float drain = max(COLOR.r * step(u, 0.085), COLOR.g * step(0.915, u));
	float grate = step(0.42, fract(UV.y * 7.0));
	col = mix(col, gutter_color.rgb * (0.55 + 0.60 * grate), drain);

	// Leaves gather where no tire goes
	float quiet = smoothstep(0.30, 0.49, abs(u - 0.5)) + 0.5 * exp(-pow(lateral * 1.6, 2.0));
	vec2 leaf_at = metres * 6.5 + vec2(soft_noise(metres * 2.3), soft_noise(metres * 2.3 + 40.0)) * 1.6;
	vec2 leaf_cell = floor(leaf_at);
	float leaf = step(1.0 - leaves * quiet * 0.42 * smoothstep(0.30, 0.62, blotch + 0.18), hash21(leaf_cell));
	vec2 in_cell = fract(leaf_at) - 0.35 - 0.3 * vec2(hash21(leaf_cell + 1.0), hash21(leaf_cell + 2.0));
	float turn = hash21(leaf_cell + 9.0) * 6.28;
	in_cell = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * in_cell;
	leaf *= step(abs(in_cell.x) * 1.1 + abs(in_cell.y) * 2.0, 0.40);
	col = mix(col, leaf_color.rgb * (0.55 + 0.9 * hash21(leaf_cell + 5.0)), leaf);

	float lamp = lamp_light(along, lateral, 0.0, width * 0.5);
	ALBEDO = col;
	ROUGHNESS = mix(0.82, 0.55, clamp(wear * 0.4 + patched * 0.6, 0.0, 1.0));
	SPECULAR = 0.35;
	EMISSION = col * LAMP_COLOUR * lamp + col * paint * 0.05 + vec3(0.10, 0.22, 0.36) * drain * grate * 0.35;
}
