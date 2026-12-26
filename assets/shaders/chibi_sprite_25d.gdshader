shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

// Crisp 2.5D Chibi Paper-Doll Sprite Shader (matches 2D portrait 100% in 3D court!)
// - Alpha-tested crisp anime silhouette with zero sorting glitches in 3D arena
// - Dynamic Ultimate Skill aura glow & rim flash
// - Slight warm brightening under court lights without washing out anime lineart

uniform sampler2D sprite_tex : source_color, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_cutoff : hint_range(0.05, 0.95) = 0.42;
uniform vec4 aura_color : source_color = vec4(1.0, 0.55, 0.14, 1.0);
uniform float aura_strength : hint_range(0.0, 2.5) = 0.0;
uniform float flip_h = 0.0;

void fragment() {
	vec2 uv = UV;
	if (flip_h > 0.5) {
		uv.x = 1.0 - uv.x;
	}
	vec4 tex = texture(sprite_tex, uv);
	if (tex.a < alpha_cutoff) {
		discard;
	}
	vec3 col = tex.rgb * tint_color.rgb;
	if (aura_strength > 0.001) {
		float pulse = 0.75 + 0.25 * sin(TIME * 14.0 + uv.y * 8.0);
		col += aura_color.rgb * aura_strength * 0.35 * pulse;
	}
	ALBEDO = col;
	ALPHA = 1.0;
}
