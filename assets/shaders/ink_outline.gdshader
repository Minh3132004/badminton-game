shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

// Soft warm plum-brown anime lineart outline (inverted-hull pass)
uniform vec4 outline_color : source_color = vec4(0.165, 0.115, 0.175, 1.0);
uniform float outline_width : hint_range(0.002, 0.08) = 0.013;

void vertex() {
	VERTEX += normalize(NORMAL) * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
