shader_type spatial;
// Procedural starfield: a giant inverted sphere with hashed point stars.
// Cheaper and more controllable than a 360 panorama texture.
render_mode unshaded, cull_front, depth_draw_never;

uniform vec3 star_colour : source_color = vec3(0.85, 0.92, 1.0);
uniform float cell_scale = 260.0;
uniform float density = 0.0045;
uniform float brightness = 2.4;

varying vec3 v_direction;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	v_direction = normalize(VERTEX);
}

void fragment() {
	vec3 dir = normalize(v_direction);
	vec3 scaled = dir * cell_scale;
	vec3 cell = floor(scaled);
	float h = hash13(cell);
	// Random point inside the cell, then a soft radial falloff.
	vec3 offset = vec3(hash13(cell + 1.7), hash13(cell + 5.3), hash13(cell + 9.1));
	float dist = length(scaled - (cell + offset));
	// Ascending edges only: reversed-edge smoothstep is undefined in GLSL and
	// behaves differently on some WebGL/ANGLE drivers.
	float core = 1.0 - smoothstep(0.0, 0.55, dist);
	float present = step(1.0 - density, h);
	float magnitude = 0.35 + 0.65 * fract(h * 437.0);
	vec3 colour = star_colour * core * present * magnitude * brightness;
	ALBEDO = colour;
	EMISSION = colour;
}
