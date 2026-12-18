shader_type spatial;
// Opaque variant (far shell): no blending, writes depth, nothing behind it is shaded twice.
// Camera-projection matte layer: colour comes from the painting, looked up by projecting the world
// position through the ORIGINAL painting camera. At the default view the result equals the painting.
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 rect = vec4(0.0, 0.0, 2720.0, 1530.0);   // layer crop in plate pixels (x, y, w, h)
uniform vec2 plate_size = vec2(2720.0, 1530.0);
uniform vec3 cam_pos = vec3(0.0, 1.8, 4.5);
uniform vec3 cam_r = vec3(1.0, 0.0, 0.0);
uniform vec3 cam_u = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_f = vec3(0.0, 0.0, -1.0);
uniform float focal = 1439.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float bright = 1.0;
uniform float dark_edge = 0.0;
uniform float alpha_mul = 1.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = wpos - cam_pos;
	float fw = dot(d, cam_f);
	vec2 px = vec2(plate_size.x * 0.5 + focal * dot(d, cam_r) / fw, plate_size.y * 0.5 - focal * dot(d, cam_u) / fw);
	vec2 uv = (px - rect.xy) / rect.zw;
	vec4 t = texture(tex, uv);
	vec3 c = t.rgb * tint.rgb * bright;
	// outside the painted area (look-around) fade to dark
	vec2 o = max(max(-px, px - plate_size), vec2(0.0));
	float out_d = clamp(max(o.x, o.y) / 500.0, 0.0, 1.0);
	c *= mix(1.0, 0.35, out_d * dark_edge);
	ALBEDO = c;
}
