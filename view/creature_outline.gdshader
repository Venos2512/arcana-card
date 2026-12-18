shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
// Viền sáng mảnh (inverted hull) cho sinh vật được chọn / gợi ý. Không nhuộm thân.
uniform vec4 col : source_color = vec4(1.0, 0.85, 0.35, 1.0);
uniform float width = 0.012;
uniform float rise : hint_range(0.0, 1.2) = 1.0;
uniform float model_height = 1.0;
void vertex() {
	VERTEX += NORMAL * width;
}
void fragment() {
	ALBEDO = col.rgb;
	EMISSION = col.rgb * 1.6;
}
