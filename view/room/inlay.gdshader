shader_type spatial;
// Glow ring along the inner opening of a painted frame (convex quad on the table plane, edges given as n.xz*p - k = signed distance).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 e0;
uniform vec3 e1;
uniform vec3 e2;
uniform vec3 e3;
uniform vec4 glow_color : source_color = vec4(0.4, 0.8, 0.4, 1.0);
uniform float glow_amount = 0.0;
uniform float add_gain = 1.0;
varying vec2 lp;
void vertex() { lp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float d = max(max(dot(e0.xy, lp) - e0.z, dot(e1.xy, lp) - e1.z), max(dot(e2.xy, lp) - e2.z, dot(e3.xy, lp) - e3.z));
	float line = exp(-pow(d / 0.04, 2.0));
	float spill = exp(-pow(max(d, 0.0) / 0.2, 2.0)) * 0.22 * step(0.0, d);
	float inner = smoothstep(0.0, -0.4, d) * 0.04;
	float a = (line + spill + inner) * glow_amount * add_gain;
	ALBEDO = glow_color.rgb * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
