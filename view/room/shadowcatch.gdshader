shader_type spatial;
// Multiplies the painted table with real light: the directional key light's shadow darkens it where
// figurines / cards stand, and other lights (candles, spell VFX) add warm light on top.
render_mode blend_mul, cull_disabled, depth_draw_never, diffuse_lambert, specular_disabled, fog_disabled;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform vec4 area = vec4(-6.4, -5.6, 12.8, 8.36);
uniform float relief = 0.05;      // used for the slope normal only; nothing is displaced
uniform float rim_strength = 0.5;
uniform float shadow_floor = 0.5;
uniform float add_gain = 0.9;
varying vec3 flatn;
varying vec2 muv;
void vertex() {
	flatn = normalize((MODELVIEW_NORMAL_MATRIX * vec3(0.0, 1.0, 0.0)));
	muv = (VERTEX.xz - area.xy) / area.zw;
	VERTEX.y += 0.0015;
}
void fragment() {
	// slope normal from the height map (per pixel, so the mesh can be a handful of triangles): raised frame borders catch and refuse light
	vec2 e = vec2(0.012, 0.012);
	float hx = textureLod(hmap, muv + vec2(e.x, 0.0), 0.0).r - textureLod(hmap, muv - vec2(e.x, 0.0), 0.0).r;
	float hz = textureLod(hmap, muv + vec2(0.0, e.y), 0.0).r - textureLod(hmap, muv - vec2(0.0, e.y), 0.0).r;
	vec3 nm = normalize(vec3(-hx * relief / (2.0 * e.x * area.z), 1.0, -hz * relief / (2.0 * e.y * area.w)));
	NORMAL = normalize(mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * nm));
	ALBEDO = vec3(1.0);
	EMISSION = vec3(shadow_floor);
	ALPHA = 1.0;
}
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// ATTENUATION carries the shadow (1 lit, 0 shadowed); remove the baseline darkening
		float r = clamp(max(dot(NORMAL, LIGHT), 0.0) / max(dot(flatn, LIGHT), 0.2), 0.0, 2.2);
		r = mix(1.0, r, rim_strength);
		DIFFUSE_LIGHT += vec3((1.0 - shadow_floor) * ATTENUATION * r);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * add_gain * max(dot(NORMAL, LIGHT), 0.0) / PI;
	}
}
