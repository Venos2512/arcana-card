// Vòng sóng xung kích / đĩa sáng cộng màu trên một quad. Tâm UV (0.5, 0.5); bán kính theo UV (0..0.5).
// fill = 1 thêm lõi sáng mềm. break_up làm vòng đứt bằng nhiễu (như khói phép).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;

#include "res://view/cardfx/arcana_noise.gdshaderinc"

uniform vec3 color = vec3(0.6, 3.0, 2.2);
uniform float radius : hint_range(0.0, 0.5) = 0.3;
uniform float width : hint_range(0.001, 0.5) = 0.04;
uniform float fill : hint_range(0.0, 1.0) = 0.0;
uniform float break_up : hint_range(0.0, 1.0) = 0.5;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
uniform float spin = 0.0;

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p);
	float ang = atan(p.y, p.x) + spin;
	float n = fbm(vec3(cos(ang) * 2.5, sin(ang) * 2.5, r * 6.0 + TIME * 1.5));
	float w = width * (1.0 + (n - 0.5) * 1.6 * break_up);
	float rd = (r - radius) / max(w, 1e-3);
	float ring = exp(-rd * rd);
	ring *= mix(1.0, smoothstep(0.25, 0.65, n), break_up);
	float core = fill * exp(-r * r / max(radius * radius * 0.5, 1e-4));
	float edge = smoothstep(0.5, 0.42, r);
	float v = (ring + core) * edge * alpha;
	ALBEDO = color * v;
	ALPHA = 1.0;
}
