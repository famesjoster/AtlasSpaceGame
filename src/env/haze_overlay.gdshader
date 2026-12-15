shader_type canvas_item;
// Screen-space atmospheric tint.
//
// Uniform tint read as a filter; this varies it with the view: thicker towards
// the bottom of the frame (looking down through more air) and thinner when
// looking up at the sky. `pitch` is the camera's forward vector dotted with the
// local up direction, so looking up thins the tint rather than brightening the
// sky.
uniform vec3 haze_colour : source_color = vec3(0.42, 0.60, 1.00);
uniform float strength = 0.0;
uniform float pitch = 0.0;

void fragment() {
	float vertical = mix(0.55, 1.15, UV.y);
	float pitch_factor = mix(1.0, 0.6, clamp(pitch, 0.0, 1.0));
	COLOR = vec4(haze_colour, clamp(strength * vertical * pitch_factor, 0.0, 0.5));
}
