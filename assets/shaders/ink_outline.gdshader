shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

// Crisp warm plum-brown Petit-Planet anime lineart outline (inverted-hull pass)
uniform vec4 outline_color : source_color = vec4(0.24, 0.16, 0.22, 1.0);
uniform float outline_width : hint_range(0.001, 0.08) = 0.008;

void vertex() {
	VERTEX += normalize(NORMAL) * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
