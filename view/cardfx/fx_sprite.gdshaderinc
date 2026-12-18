// Phần chung của fx_sprite (trộn thường) và fx_sprite_add (cộng sáng, dùng cho bóng mờ).
// Quái là sprite phẳng lúc nhảy ra khỏi thẻ:
// - contain = 1: phần nằm sau mặt thẻ chỉ hiện qua ô cửa sổ (chiếu đúng phối cảnh), có đường sáng ở mặt cắt.
// - flash: màu cộng lên (loé triệu hồi). rim: viền phép từ mép alpha. dissolve: tan bằng nhiễu, mép nóng.
#include "res://view/cardfx/arcana_noise.gdshaderinc"

uniform sampler2D base_map : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec3 flash = vec3(0.0);
uniform vec3 rim_color = vec3(0.62, 1.76, 1.38);
uniform float rim : hint_range(0.0, 3.0) = 0.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform vec3 edge_color = vec3(0.6, 3.0, 2.2);
uniform float contain : hint_range(0.0, 1.0) = 0.0;
uniform vec4 win_rect = vec4(-0.4, -0.2, 0.4, 0.65);   // ô cửa sổ trong không gian mặt thẻ (xmin, ymin, xmax, ymax)
uniform mat4 card_w2o;                                  // world -> mặt thẻ; mặt thẻ là z = 0, +z là phía camera

varying vec3 v_ws;

void vertex() {
	v_ws = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec4 sprite_color(vec2 uv, vec3 cam_ws, float time) {
	vec4 c = texture(base_map, uv) * base_color;
	vec2 px = 3.0 / vec2(textureSize(base_map, 0));
	float a4 = texture(base_map, uv + vec2(px.x, 0.0)).a + texture(base_map, uv - vec2(px.x, 0.0)).a
			 + texture(base_map, uv + vec2(0.0, px.y)).a + texture(base_map, uv - vec2(0.0, px.y)).a;
	float outline = clamp(a4 * 0.25 * 1.4 - c.a * 0.2, 0.0, 1.0);
	float inner = clamp(c.a - a4 * 0.25, 0.0, 1.0) * 2.0;
	c.rgb += rim_color * inner * rim;
	c.rgb += flash * c.a;
	float halo = outline * (1.0 - c.a) * rim * 0.6;
	float na = clamp(c.a + halo, 0.0, 1.0);
	c.rgb = (c.rgb * c.a + rim_color * halo) / max(na, 1e-3);
	c.a = na;

	if (contain > 0.001) {
		vec3 p = (card_w2o * vec4(v_ws, 1.0)).xyz;
		vec3 cam = (card_w2o * vec4(cam_ws, 1.0)).xyz;
		vec2 q = p.xy;
		if (p.z < 0.0 && cam.z > 0.0) q = cam.xy + (p.xy - cam.xy) * (cam.z / (cam.z - p.z));   // nhìn xuyên mặt thẻ tại q
		vec2 d_in = min(q - win_rect.xy, win_rect.zw - q);
		float inside = min(d_in.x, d_in.y);
		float keep = p.z >= 0.0 ? 1.0 : smoothstep(-0.003, 0.003, inside);
		c.a *= mix(1.0, keep, contain);
		float seam = exp(-abs(p.z) * 90.0) * contain;
		c.rgb += rim_color * seam * 1.2;
	}

	if (dissolve > 0.001) {
		float n = fbm(vec3(uv * 9.0, time * 0.6));
		float d = n - dissolve * 1.05 + 0.02;
		c.rgb += edge_color * clamp(1.0 - d / 0.07, 0.0, 1.0) * c.a;
		c.a *= smoothstep(0.0, 0.02, d);
	}
	return c;
}
