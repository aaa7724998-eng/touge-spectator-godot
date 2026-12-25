shader_type canvas_item;

// Lines that rush towards a point, redrawn twelve times a second like an animation on twos.
uniform vec4 ink : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec2 centre = vec2(0.5, 0.5);
uniform float aspect = 1.0;            // width / height
uniform float clear_part = 0.35;       // how much of the middle stays free
uniform float lines = 150.0;
uniform float strength = 1.0;
uniform bool sideways = false;         // straight lines across instead of a burst

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	float beat = floor(TIME * 12.0);
	float a;
	if (sideways) {
		float row = floor(UV.y * lines * 0.5);
		float start = fract(hash(row + 3.0) + beat * (0.05 + 0.08 * hash(row)));
		float len = 0.15 + 0.5 * hash(row + 9.0);
		float inside = step(start, UV.x) * step(UV.x, start + len);
		float slim = abs(fract(UV.y * lines * 0.5) - 0.5);
		a = inside * step(slim, 0.18 * hash(row + 5.0)) * step(0.35, hash(row + 1.0));
	} else {
		vec2 d = (UV - centre) * vec2(aspect, 1.0);
		float angle = atan(d.y, d.x) / 6.28318 + 0.5;
		float id = floor(angle * lines);
		float across = abs(fract(angle * lines) - 0.5) * 2.0;
		float from = clear_part * (0.75 + 0.7 * hash(id + beat * 3.0));
		float reach = clamp((length(d) - from) / 0.45, 0.0, 1.0);
		a = step(across, reach * (0.25 + 0.7 * hash(id * 1.7 + beat))) * step(0.25, hash(id + 0.5));
	}
	COLOR = vec4(ink.rgb, ink.a * a * strength);
}
