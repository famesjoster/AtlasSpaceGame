shader_type spatial;
// A thin cloud shell: a transparent sphere with procedural cloud coverage.
// Alpha comes from 3D value noise over the direction, thresholded by the
// planet's cloud_cover. Cheap: one sphere, a few noise samples per pixel.
render_mode blend_mix, depth_draw_never, cull_back;

uniform float coverage = 0.3;
uniform vec3 cloud_colour : source_color = vec3(0.90, 0.92, 0.95);
uniform float scale = 6.0;
uniform float opacity = 0.85;

varying vec3 cloud_dir;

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
	cloud_dir = normalize(VERTEX);
}

void fragment() {
	float n = value_noise(cloud_dir * scale)
		+ 0.5 * value_noise(cloud_dir * scale * 2.1);
	n /= 1.5;
	float threshold = 1.0 - clamp(coverage, 0.0, 0.95);
	float alpha = smoothstep(threshold, threshold + 0.18, n);
	// Lit by the star: the day side of the shell is bright, the night side
	// falls into shadow, which is what makes the clouds read as volume rather
	// than a flat white decal.
	ALBEDO = cloud_colour;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	ALPHA = alpha * opacity;
}
