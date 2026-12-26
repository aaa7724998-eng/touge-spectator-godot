shader_type canvas_item;

// For a moment the race is a page: ink, paper and dots. Only red survives.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform vec4 paper : source_color = vec4(0.96, 0.94, 0.88, 1.0);
uniform vec4 ink : source_color = vec4(0.03, 0.03, 0.05, 1.0);
uniform vec4 red : source_color = vec4(0.88, 0.08, 0.10, 1.0);
uniform vec2 centre = vec2(0.5, 0.45);
uniform float gone : hint_range(0.0, 1.0) = 0.0;      // the page is pulled away
uniform float flash : hint_range(0.0, 1.0) = 0.0;

float tone(vec2 uv) {
	return 1.0 - exp(-dot(textureLod(screen, uv, 0.0).rgb, vec3(0.45, 0.42, 0.25)) * 4.2);
}

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	float size = 1.0 / (px.x * 1080.0);              // drawn for a page 1080 wide
	vec2 at = SCREEN_UV / px / size;
	float edge_of_page = SCREEN_UV.x + (SCREEN_UV.y - 0.5) * 0.35;
	float left = gone * 1.5 - 0.2;
	if (gone > 0.0 && edge_of_page < left) {
		discard;
	}
	vec3 seen = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float l = tone(SCREEN_UV);

	// Dots at 45 degrees, the darker the bigger
	vec2 cell = fract(mat2(vec2(0.707, 0.707), vec2(-0.707, 0.707)) * at / 11.0) - 0.5;
	float dots = smoothstep(-0.05, 0.05, length(cell) - (0.72 - l * 1.05));
	float light = l > 0.56 ? 1.0 : (l < 0.13 ? 0.0 : dots);

	// Contours: black on paper, white in the dark
	vec2 o = px * size * 1.8;
	float gx = tone(SCREEN_UV + vec2(o.x, 0.0)) - tone(SCREEN_UV - vec2(o.x, 0.0));
	float gy = tone(SCREEN_UV + vec2(0.0, o.y)) - tone(SCREEN_UV - vec2(0.0, o.y));
	float line = smoothstep(0.13, 0.26, length(vec2(gx, gy)));
	light = mix(light, l > 0.38 ? 0.0 : 1.0, line);

	// Lines towards the two of them
	vec2 d = (SCREEN_UV - centre) * vec2(px.y / px.x, 1.0);
	float angle = (atan(d.y, d.x) / 6.28318 + 0.5) * 190.0;
	float id = floor(angle);
	float reach = clamp((length(d) - 0.17 - 0.16 * hash(id)) / 0.35, 0.0, 1.0);
	float rays = step(abs(fract(angle) - 0.5) * 2.0, reach * (0.2 + 0.8 * hash(id * 1.7))) * step(0.42, hash(id + 0.5));
	light = mix(light, hash(id + 9.0) > 0.45 ? 1.0 : 0.0, rays);

	vec3 page = mix(ink.rgb, paper.rgb, light);
	page = mix(page, red.rgb, step(0.16, seen.r - max(seen.g, seen.b) * 1.35) * (1.0 - rays));
	page = mix(page, ink.rgb, step(edge_of_page - left, 0.012) * step(0.001, gone));
	COLOR = vec4(mix(page, vec3(1.0), flash), 1.0);
}
