shader_type spatial;
render_mode cull_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 ink : source_color = vec3(0.953, 0.984, 1.0);
uniform bool skin = false;
// XY are the left/right sleeve pulls. ZW are left/right hip compression.
instance uniform vec4 drape : instance_index(0) = vec4(0.0);
varying float relief;
// Linear data. Roughness occupies alpha, independently of coverage.
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;

void vertex() {
	relief = 1.0;
	// GLB vertex colours are linear. Compatibility shades in sRGB.
	if (!skin) {
		// The lower atlas row contains shorts, sleeves and shoes, in order.
		bool lower = UV.y > 0.655;
		bool shorts = lower && UV.x < 0.24;
		bool fabric = UV.y > 0.01 && UV.y < 0.97 && (!lower || UV.x < 0.76);
		if (fabric) {
			float pull = mix(drape.x, drape.y, COLOR.g);
			float bend = mix(drape.z, drape.w, COLOR.g);
			float hem = lower ? 0.0 : smoothstep(0.33, 0.53, UV.y);
			// Ease folds out across the seat as the front bunches up.
			float slack = 1.0 - 0.75 * smoothstep(0.12, 0.17, UV.x);
			float strain = shorts ? bend * slack : mix(pull, 0.65 * bend - 0.45 * pull, hem);
			float ridge = (COLOR.b - 0.5) * 2.0;
			// Fade normal displacement near the hems to keep split normals
			// together. The outer edge of the shorts rides up over the thigh.
			if (shorts) {
				float cuff = smoothstep(0.855, 0.901, UV.y);
				ridge *= 1.0 - cuff;
				VERTEX.y += 0.008 * cuff * bend * (1.0 - smoothstep(0.01, 0.065, abs(UV.x - 0.122)));
			}
			VERTEX += NORMAL * (ridge * strain * (shorts ? 0.006 : 0.0045));
			VERTEX.y += hem * pull * abs(COLOR.g - 0.5) * 0.019;
			relief = shorts ? 0.40 + 1.15 * strain : 0.57 + 0.94 * strain;
			COLOR.r *= 1.0 + ridge * strain * 0.17;
			if (shorts) COLOR.r *= 1.38;
		}
		// (1,1) marks shirt graphics on the shared white surface.
		COLOR.rgb = COLOR.r * ((UV.x > 0.99 && UV.y > 0.99) ? ink : tint);
	} else if (OUTPUT_IS_SRGB) {
		COLOR.rgb = 1.055 * pow(COLOR.rgb, vec3(1.0 / 2.4)) - 0.055;
	}
}

void fragment() {
	// Unpatterned sections use the edge of the atlas.
	bool patterned = UV.y > 0.01 && UV.y < 0.97;
	vec4 texel = vec4(0.5, 0.5, 0.5, 0.94);
	if (skin || patterned) {
		texel = texture(detail, UV);
	}
	NORMAL_MAP = vec3(texel.rg, 1.0);
	NORMAL_MAP_DEPTH = skin ? 0.65 : 0.90 * relief;
	ROUGHNESS = texel.a;
	float tone = (texel.b - 0.5) * relief;
	vec3 base = skin ? COLOR.rgb * (1.0 + tone * vec3(0.16, 0.29, 0.32))
	                 : COLOR.rgb * (1.0 + tone * 0.84);
	ALBEDO = base * (skin ? 0.825 : 0.79);
	// Keep the broad reflected light independent of the fine weave.
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	EMISSION = ALBEDO * (0.046 + 0.046 * up);
	vec3 rim = skin ? vec3(0.16, 0.125, 0.11) : vec3(0.11, 0.14, 0.19);
	EMISSION += rim * edge * edge * (0.77 + 0.23 * up);
}

void light() {
	// Wrap the existing key and fill around curved surfaces. Retain cast
	// shadows, with a warmer, wider transition across the skin.
	float facing = dot(NORMAL, LIGHT);
	float horizon = 0.5 + 0.5 * facing;
	float diffuse = horizon * mix(skin ? 0.34 : 0.10, 1.0, horizon);
	// At grazing angles most of the light is indirect. Fade the shadow
	// map there to avoid a hard seam across a calf turning away from light.
	float direct = smoothstep(-0.15, 0.75, facing);
	float shadow = mix(1.0, ATTENUATION, direct * (skin ? 0.47 : 0.70));
	vec3 scatter = skin ? mix(vec3(1.05, 0.81, 0.75), vec3(1.0), diffuse) : vec3(1.0);
	DIFFUSE_LIGHT += scatter * (LIGHT_COLOR / PI) * diffuse * shadow * 0.83;

	// Soft, broken highlights on skin and a broader satin lobe on knit.
	float gloss = 1.0 - ROUGHNESS;
	float half_dot = clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0);
	float spec = pow(half_dot, 7.0 + 90.0 * gloss * gloss);
	float energy = skin ? 0.24 * gloss : 0.29 * gloss;
	SPECULAR_LIGHT += (LIGHT_COLOR / PI) * (spec * energy * direct * ATTENUATION);
}
