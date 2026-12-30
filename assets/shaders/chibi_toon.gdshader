shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;

// Petit-Planet / HoYoverse Cozy Anime NPR Shader:
// - Soft wrap cel lighting with warm peach/lavender shadows (never muddy gray!)
// - Baked Vertex Color AO (COLOR.r) warmly tinted in bangs/chin/collar/pleat crevices
// - Curved Anime Hair Angel-Ring glossy highlight
// - Crisp pastel Fresnel rim light + dynamic Ultimate Aura

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform bool use_texture = false;
uniform vec4 shadow_tint : source_color = vec4(0.88, 0.80, 0.90, 1.0);
uniform float cel_threshold : hint_range(-0.5, 0.5) = -0.14;
uniform float cel_smoothness : hint_range(0.005, 0.35) = 0.14;

uniform vec4 rim_color : source_color = vec4(0.96, 0.98, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.36;
uniform float rim_power : hint_range(1.0, 8.0) = 3.6;
uniform float hair_gloss : hint_range(0.0, 1.0) = 0.0;
uniform float specular_strength : hint_range(0.0, 1.0) = 0.0;

uniform vec4 aura_color : source_color = vec4(1.0, 0.55, 0.14, 1.0);
uniform float aura_strength : hint_range(0.0, 2.5) = 0.0;

varying float v_ao;

void vertex() {
	v_ao = clamp(COLOR.r, 0.55, 1.0);
}

void fragment() {
	vec4 base = albedo_color;
	if (use_texture) {
		vec4 tex = texture(albedo_texture, UV);
		base.rgb *= tex.rgb;
		base.a *= tex.a;
	}
	// Warm baked Vertex AO in crevices (bangs shadow on forehead, chin, collar, skirt pleats)
	vec3 ao_tint = mix(shadow_tint.rgb, vec3(1.0), v_ao);
	ALBEDO = base.rgb * ao_tint;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;

	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 em = vec3(0.0);
	// Soft luminous pastel rim light (signature Petit Planet silhouette pop!)
	if (rim_strength > 0.001) {
		float fres = pow(1.0 - ndv, rim_power);
		float rim_band = smoothstep(0.28, 0.62, fres);
		em += rim_color.rgb * rim_band * rim_strength * 0.42;
	}
	// Subtle upward sky-bounce ambient on hair & clothes so nothing ever looks dark/flat
	float sky_b = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);
	em += ALBEDO * (0.06 + 0.05 * sky_b);

	if (aura_strength > 0.001) {
		float pulse = 0.80 + 0.20 * sin(TIME * 18.0 + FRAGCOORD.y * 0.05);
		float aura_rim = smoothstep(0.18, 0.68, pow(1.0 - ndv, 2.0));
		em += aura_color.rgb * (aura_rim * 1.55 + 0.14) * aura_strength * pulse;
	}
	EMISSION = em;
}

void light() {
	float key_strength = clamp(max(LIGHT_COLOR.r, max(LIGHT_COLOR.g, LIGHT_COLOR.b)), 0.0, 1.0);
	if (key_strength > 0.35) {
		float ndl = dot(NORMAL, LIGHT);
		float lit = smoothstep(cel_threshold - cel_smoothness, cel_threshold + cel_smoothness, ndl);
		float att = clamp(ATTENUATION, 0.0, 1.0);
		float band = lit * att;
		float hi = 0.0;
		if (specular_strength > 0.001) {
			hi += smoothstep(0.76, 0.90, ndl) * att * 0.10 * specular_strength;
		}
		if (hair_gloss > 0.01) {
			// HoYoverse curved angel-ring specular band across upper hair dome
			vec3 h = normalize(LIGHT + VIEW);
			float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
			float halo_ring = smoothstep(0.84, 0.91, ndh) - smoothstep(0.95, 0.99, ndh) * 0.35;
			hi += max(0.0, halo_ring) * band * hair_gloss * 0.36;
		}
		vec3 shadow_col = ALBEDO * shadow_tint.rgb * 0.94;
		vec3 lit_col = ALBEDO * 0.97 + vec3(hi) * LIGHT_COLOR;
		vec3 target = mix(shadow_col, lit_col, band);
		DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, target);
	}
}
