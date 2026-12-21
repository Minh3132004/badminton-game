shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D backdrop_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 bottom_fade_color : source_color = vec3(0.05, 0.08, 0.14);
uniform vec3 top_fade_color : source_color = vec3(0.04, 0.07, 0.16);
uniform float brightness : hint_range(0.5, 1.5) = 1.04;
uniform float shimmer_strength : hint_range(0.0, 0.12) = 0.035;

void fragment() {
	vec3 col = texture(backdrop_tex, UV).rgb * brightness;

	// Subtle luminous anime sky / light-beam breathing (ultra-cheap 1-instruction ALU!)
	float glow_wave = 1.0 + shimmer_strength * sin(TIME * 1.35 + UV.x * 9.4247) * (1.0 - UV.y);
	col *= glow_wave;

	// Seamless soft blend at extreme bottom, top, and side edges so zero hard seam appears in 3D!
	float bot_f = smoothstep(0.90, 1.0, UV.y);
	col = mix(col, bottom_fade_color, bot_f);

	float top_f = smoothstep(0.08, 0.0, UV.y);
	col = mix(col, top_fade_color, top_f);

	float side_f = smoothstep(0.055, 0.0, UV.x) + smoothstep(0.945, 1.0, UV.x);
	col = mix(col, mix(top_fade_color, bottom_fade_color, UV.y), clamp(side_f, 0.0, 1.0));

	ALBEDO = col;
}
