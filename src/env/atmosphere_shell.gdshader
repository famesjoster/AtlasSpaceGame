shader_type spatial;
// Limb glow for an atmosphere, seen from outside.
//
// A slightly larger sphere rendered additively: the glow is strongest where
// the surface turns edge-on to the camera and vanishes face-on, which is what
// makes a thin halo around the planet's limb. Cheap: one sphere, no
// volumetrics, no per-pixel ray marching.
render_mode unshaded, blend_add, cull_back, depth_draw_never;

uniform vec4 atmosphere_colour : source_color = vec4(0.42, 0.60, 1.0, 1.0);
uniform float density = 1.0;
uniform float sharpness = 3.0;

void fragment() {
	// NORMAL and VIEW are both in view space in Godot's spatial shaders.
	float rim = 1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float glow = pow(rim, sharpness) * density;
	ALBEDO = atmosphere_colour.rgb * glow;
	ALPHA = 1.0;
}
