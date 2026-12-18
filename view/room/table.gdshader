shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform vec4 area = vec4(-6.4, -5.6, 12.8, 8.36);   // x0, z0, w, d of the texture in world
uniform float relief = 0.05;
uniform float gain = 1.0;
varying vec2 tuv;
void vertex() {
	tuv = (VERTEX.xz - area.xy) / area.zw;
	
}
void fragment() {
	ALBEDO = texture(tex, tuv).rgb * gain;
}
