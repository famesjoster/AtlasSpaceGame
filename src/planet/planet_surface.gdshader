shader_type spatial;
// Planet surface: flat-shaded vertex colour, lit normally, darkened under the
// cloud layer.
//
// The shadow is sampled from the same noise the cloud shell uses, at the same
// direction - a cheap approximation of "clouds dim the ground below them".
// It is not a real shadow (no offset by the sun direction, no occlusion), but
// it is one noise lookup and it reads correctly from orbit.

uniform float cloud_cover = 0.0;
uniform float cloud_scale = 6.0;
uniform float shadow_strength = 0.55;

varying vec3 surface_dir;

float hash1(float n) {
	return fract(sin(n) * 43758.5453);
}

float value_noise(vec3 x) {
	vec3 p = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float n = p.x + p.y * 57.0 + 113.0 * p.z;
	return mix(
		mix(mix(hash1(n + 0.0), hash1(n + 1.0), f.x),
			mix(hash1(n + 57.0), hash1(n + 58.0), f.x), f.y),
		mix(mix(hash1(n + 113.0), hash1(n + 114.0), f.x),
			mix(hash1(n + 170.0), hash1(n + 171.0), f.x), f.y),
		f.z
	);
}

void vertex() {
	surface_dir = normalize(VERTEX);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;

	if (cloud_cover > 0.0) {
		float n = value_noise(surface_dir * cloud_scale)
			+ 0.5 * value_noise(surface_dir * cloud_scale * 2.1);
		n /= 1.5;
		float threshold = 1.0 - clamp(cloud_cover, 0.0, 0.95);
		float covered = smoothstep(threshold, threshold + 0.18, n);
		ALBEDO *= mix(1.0, 1.0 - shadow_strength, covered);
	}
}
