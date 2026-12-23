shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

uniform vec4 asphalt_dark : source_color = vec4(0.09, 0.10, 0.13, 1.0);
uniform vec4 asphalt_light : source_color = vec4(0.13, 0.14, 0.18, 1.0);
uniform vec4 center_line_color : source_color = vec4(0.96, 0.76, 0.20, 1.0);
uniform vec4 edge_line_color : source_color = vec4(0.84, 0.88, 0.95, 1.0);
uniform vec4 gutter_color : source_color = vec4(0.28, 0.31, 0.38, 1.0);

void fragment() {
	float u = UV.x;
	float v = UV.y;

	// Subtle stylized speed-grain & lane wear
	float grain = sin(v * 28.0) * 0.5 + 0.5;
	float lane_wear = exp(-pow((abs(u - 0.5) - 0.23) * 14.0, 2.0));
	vec3 col = mix(asphalt_dark.rgb, asphalt_light.rgb, lane_wear * 0.55 + grain * 0.08);
	float rough = 0.68 - lane_wear * 0.18;
	vec3 emiss = vec3(0.0);

	// Dashed yellow centerline
	float center_mask = step(abs(u - 0.5), 0.011);
	float dash_mask = step(0.32, fract(v * 0.75));
	float cl = center_mask * dash_mask;
	col = mix(col, center_line_color.rgb, cl);
	emiss += center_line_color.rgb * cl * 0.28;

	// Crisp white shoulder lines
	float edge_l = step(abs(u - 0.085), 0.010);
	float edge_r = step(abs(u - 0.915), 0.010);
	float el = max(edge_l, edge_r);
	col = mix(col, edge_line_color.rgb, el);
	emiss += edge_line_color.rgb * el * 0.18;

	// Gutter strips (driven by vertex color COLOR.r = left, COLOR.g = right)
	float gl = COLOR.r * step(u, 0.085);
	float gr = COLOR.g * step(0.915, u);
	float grate = step(0.42, fract(v * 7.0));
	float g_mask = max(gl, gr);
	col = mix(col, gutter_color.rgb * (0.75 + 0.45 * grate), g_mask);
	// Subtle blue-cyan edge glint so spectators clearly spot gutter-hook zones
	emiss += vec3(0.18, 0.48, 0.85) * g_mask * grate * 0.32;

	// Subtle overhead lamp pool pulse along road every ~36m (UV.y = dist/6 -> period 6.0)
	float lamp_pulse = exp(-pow((fract(v / 6.0) - 0.5) * 5.2, 2.0));
	col += vec3(0.06, 0.045, 0.02) * lamp_pulse;

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.08;
	EMISSION = emiss;
}
