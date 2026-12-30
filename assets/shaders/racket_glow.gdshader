shader_type spatial;
render_mode unshaded, cull_disabled;

// Emissive Energy / Animated Rainbow Flame shader for 3D Racket Glow crests & charms
uniform vec4 glow_color : source_color = vec4(1.0, 0.55, 0.14, 1.0);
uniform float glow_energy : hint_range(0.5, 4.0) = 1.85;
uniform bool rainbow_mode = false;
uniform float rainbow_speed : hint_range(0.1, 6.0) = 1.6;

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	float pulse = 0.88 + 0.12 * sin(TIME * 6.5 + v_local_pos.y * 8.0);
	vec3 col = glow_color.rgb;
	if (rainbow_mode) {
		float hue = fract(v_local_pos.y * 1.15 - v_local_pos.x * 0.65 - TIME * rainbow_speed * 0.35);
		col = hsv2rgb(vec3(hue, 0.96, 1.0));
	}
	ALBEDO = col * glow_energy * pulse;
}
