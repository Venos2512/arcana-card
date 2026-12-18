// Mặt thẻ có "cửa sổ" parallax: tranh bên trong nằm sâu sau khung, tách lớp bg / mid (quái) / fg.
// Không gian vật thể: mặt thẻ nằm trên mặt phẳng XY, quay về +Z (phía camera); -Z là "vào trong thẻ".
// UV gốc trên-trái như Godot. window = (x, y, w, h) của ô tranh theo UV.
// Khung (frame) nhận ánh sáng thật của cảnh; phần tranh trong cửa sổ tự phát sáng (emission).
// CardSummonFx điều khiển: charge, portal, mid_hide, burn, hover.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://view/cardfx/arcana_noise.gdshaderinc"

uniform sampler2D frame_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D bg_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D mid_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D fg_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : filter_linear, repeat_disable;
uniform sampler2D frame_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_frame_normal = false;
// depth/height map của khung: đẩy lưới mặt thẻ ra +Z (displacement thật) và tối khe (AO)
uniform sampler2D frame_height : hint_default_black, filter_linear, repeat_disable;
uniform bool has_frame_height = false;
uniform float displacement : hint_range(0.0, 0.05) = 0.012;
uniform float height_ao : hint_range(0.0, 1.0) = 0.45;
uniform float normal_strength : hint_range(0.0, 3.0) = 1.6;
uniform bool has_mid = true;
uniform bool has_fg = true;
uniform bool has_depth = true;

uniform vec4 window = vec4(0.0525, 0.0587, 0.895, 0.656);
uniform vec2 card_size = vec2(0.95, 1.734);
uniform float overscan = 0.06;
uniform float bg_depth = 0.16;
uniform float mid_depth = 0.06;
uniform float fg_depth = -0.02;
uniform float depth_amt : hint_range(0.0, 1.0) = 0.6;

uniform vec3 glow_color : source_color = vec3(0.31, 0.88, 0.69);
uniform vec3 ember_color = vec3(4.0, 1.4, 0.35);
uniform float window_energy = 1.0;
uniform float frame_emis : hint_range(0.0, 1.0) = 0.16;
uniform float foil : hint_range(0.0, 2.0) = 0.8;
uniform float charge : hint_range(0.0, 1.0) = 0.0;
uniform float portal : hint_range(0.0, 1.0) = 0.0;
uniform vec2 portal_center = vec2(0.5, 0.55);   // UV trong cửa sổ, gốc trên-trái
uniform float mid_hide : hint_range(0.0, 1.0) = 0.0;
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform vec3 back_color : source_color = vec3(0.05, 0.05, 0.07);

varying vec3 v_os;
varying vec3 v_cam_os;

void vertex() {
	if (has_frame_height) {
		VERTEX.z += textureLod(frame_height, UV, 0.0).r * displacement;
	}
	v_os = VERTEX;
	v_cam_os = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// Cháy: nhiễu + quét từ mép dưới lên. >0 là còn giấy.
float burn_field(vec2 uv) {
	float n = fbm(vec3(uv * vec2(7.0, 10.5), 3.1));
	float sweep = (1.0 - uv.y) * 0.55 + (1.0 - uv.x) * 0.1;
	return (n * 0.55 + sweep) - (burn * 1.25 - 0.08);
}

// Chỗ tia nhìn qua điểm này cắt mặt phẳng ở độ sâu d (đơn vị vật thể), đổi ra độ lệch UV của cửa sổ.
vec2 ray_offset(vec3 r, float d) {
	vec2 off = r.xy / max(abs(r.z), 0.08) * d;
	return vec2(off.x, -off.y) / (card_size * window.zw);
}

// UV cửa sổ (0..1) -> UV lớp tranh (có overscan)
vec2 layer_uv(vec2 w) { return (w - 0.5) / (1.0 + overscan) + 0.5; }
// Phản chiếu khi lệch quá overscan thay vì kéo dãn mép
vec2 mirror_uv(vec2 u) { return 1.0 - abs(1.0 - mod(u, 2.0)); }

vec2 rot2(vec2 p, float a) { float s = sin(a); float c = cos(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }

void fragment() {
	vec2 uv = UV;
	if (burn > 0.001 && burn_field(uv) < 0.0) discard;
	float t = TIME;
	vec3 ray = normalize(v_os - v_cam_os);   // camera -> bề mặt; mặt trước có ray.z < 0

	if (ray.z > 0.0) {
		// mặt sau (dự phòng khi không có mesh Back): nền tối viền vàng, cắt theo đường bao thẻ
		vec2 wb = (uv - window.xy) / window.zw;
		bool ow = any(lessThan(wb, vec2(0.0))) || any(greaterThan(wb, vec2(1.0)));
		if (ow && texture(frame_tex, uv).a < 0.5) discard;
		vec2 e = min(uv, 1.0 - uv);
		float rim = smoothstep(0.03, 0.0, abs(min(e.x, e.y) - 0.04));
		ALBEDO = back_color + rim * vec3(0.6, 0.45, 0.2);
		ROUGHNESS = 0.6;
	} else {
		vec2 wuv = (uv - window.xy) / window.zw;
		vec4 frame = texture(frame_tex, uv);
		// ngoài ô tranh mà khung trong suốt = bên ngoài thẻ (nền đã cắt bằng make_frame_cutout.py)
		bool outside_win = any(lessThan(wuv, vec2(0.0))) || any(greaterThan(wuv, vec2(1.0)));
		if (outside_win && frame.a < 0.5) discard;
		float in_win = outside_win ? 0.0 : 1.0 - frame.a;

		// ---- nền + relief (3 bước dò parallax-occlusion trên depth map)
		vec2 bg_w = wuv + ray_offset(ray, bg_depth);
		if (has_depth) {
			for (int k = 0; k < 3; k++) {
				float h = textureLod(depth_tex, mirror_uv(layer_uv(bg_w)), 0.0).r;
				bg_w = wuv + ray_offset(ray, bg_depth * (1.0 - h * depth_amt));
			}
		}
		// cổng: xoáy quanh điểm triệu hồi
		vec2 asp = vec2(window.z * card_size.x, window.w * card_size.y) / (window.w * card_size.y);
		vec2 pv = (bg_w - portal_center) * asp;
		float pr = length(pv);
		float swirl = portal * (1.8 / (1.0 + pr * 9.0)) + portal * 0.4 * sin(t * 1.7);
		vec2 sw = rot2(pv, swirl) * (1.0 - portal * 0.35 * exp(-pr * 5.0));
		bg_w = portal_center + sw / asp;

		vec3 col = texture(bg_tex, mirror_uv(layer_uv(bg_w))).rgb;
		col = mix(col, vec3(0.05, 0.12, 0.13), 0.12);

		// ---- lớp quái
		if (has_mid) {
			vec2 m_w = wuv + ray_offset(ray, mid_depth);
			vec4 mid = texture(mid_tex, layer_uv(m_w));
			float sh = texture(mid_tex, layer_uv(m_w + vec2(0.012, 0.018))).a;
			col *= 1.0 - sh * 0.35 * (1.0 - mid_hide);
			float rim_a = mid.a - texture(mid_tex, layer_uv(m_w + vec2(-0.006, 0.006))).a;
			vec3 mc = mid.rgb + clamp(rim_a, 0.0, 1.0) * glow_color * (0.6 + 2.0 * charge);
			mc += glow_color * mid_hide * 1.0;
			float ma = mid.a * clamp(1.0 - mid_hide * 1.6, 0.0, 1.0);
			col = mix(col, mc, ma);
		}

		// ---- ánh sáng cổng: vòng + tia
		if (portal > 0.001) {
			float ang = atan(pv.y, pv.x);
			float rays = pow(clamp(0.5 + 0.5 * sin(ang * 9.0 + t * 2.3), 0.0, 1.0) * clamp(0.5 + 0.5 * sin(ang * 5.0 - t * 1.6), 0.0, 1.0), 3.0);
			float core = exp(-pr * pr * 90.0 / max(portal, 0.05));
			float ring_r = 0.08 + 0.32 * portal;
			float rd = (pr - ring_r) * 28.0;
			float ring = exp(-rd * rd) * (0.7 + 0.3 * vnoise(vec3(ang * 3.0, t * 3.0, 0.0)));
			col += glow_color * (rays * exp(-pr * 3.5) * 0.8 + ring * 1.3 + core * 0.5) * portal;
		}

		// ---- tiền cảnh (trước mặt quái)
		if (has_fg) {
			vec4 fg = texture(fg_tex, layer_uv(wuv + ray_offset(ray, fg_depth)));
			col = mix(col, fg.rgb, fg.a);
		}

		// ---- bóng của khung đổ vào trong cửa sổ
		vec2 sh_off = ray_offset(ray, bg_depth * 0.35) * window.zw;
		float fs1 = texture(frame_tex, uv + sh_off).a;
		float fs2 = texture(frame_tex, uv + sh_off * 2.2).a;
		col *= 1.0 - clamp(fs1 * 0.55 + fs2 * 0.25, 0.0, 1.0);

		vec2 vq = wuv * 2.0 - 1.0;
		col *= 1.0 - 0.28 * clamp(dot(vq * vq, vec2(0.5)), 0.0, 1.0);

		float edge_d = min(min(wuv.x, 1.0 - wuv.x), min(wuv.y, 1.0 - wuv.y));
		col += glow_color * exp(-edge_d * 26.0) * (charge * 1.1 + hover * 0.3) * (0.75 + 0.25 * sin(t * 6.0 + wuv.y * 20.0));

		// ---- khung: ánh kim chạy theo góc nhìn trên phần vàng, ngọc teal sáng khi tụ lực
		float lum = dot(frame.rgb, vec3(0.3, 0.59, 0.11));
		float gold = clamp((frame.r - frame.b) * 2.5, 0.0, 1.0) * clamp(lum * 1.6, 0.0, 1.0);
		float band = dot(uv, vec2(0.6, -1.0)) + ray.x * 1.6 + ray.y * 1.1;
		float sheen = pow(clamp(1.0 - abs(fract(band * 0.8) - 0.5) * 4.0, 0.0, 1.0), 4.0);
		vec3 frame_emit = frame.rgb * frame_emis + gold * sheen * foil * vec3(1.0, 0.85, 0.55) * (1.0 + hover);
		float teal = clamp((frame.g - frame.r) * 3.0, 0.0, 1.0) * clamp(frame.b * 2.0, 0.0, 1.0);
		frame_emit += teal * glow_color * (0.5 + charge * 3.0);

		vec3 emit = mix(frame_emit, col * window_energy, in_win);
		vec3 alb = frame.rgb * (1.0 - in_win);

		// ---- viền cháy (than hồng)
		if (burn > 0.001) {
			float bf = burn_field(uv);
			float e1 = clamp(1.0 - bf / 0.05, 0.0, 1.0);
			float e2 = clamp(1.0 - bf / 0.12, 0.0, 1.0);
			alb *= 1.0 - e2 * 0.85;
			emit = mix(emit, emit * 0.15, e2);
			emit += ember_color * pow(e1, 2.0) * 1.6 + glow_color * pow(e1, 6.0) * 2.0;
		}

		// normal map chỉ cho khung; ô tranh phẳng
		if (has_frame_normal) {
			NORMAL_MAP = mix(texture(frame_normal, uv).rgb, vec3(0.5, 0.5, 1.0), in_win);
			NORMAL_MAP_DEPTH = normal_strength;
		}
		ALBEDO = alb;
		EMISSION = emit;
		ROUGHNESS = mix(0.55, 0.3, gold);
		METALLIC = gold * 0.6 * (1.0 - in_win);
		if (has_frame_height) {
			float hh = texture(frame_height, uv).r;
			AO = mix(1.0, mix(1.0 - height_ao, 1.0, smoothstep(0.0, 0.45, hh)), 1.0 - in_win);
			AO_LIGHT_AFFECT = 0.35;
		}
		SPECULAR = 0.5 * (1.0 - in_win);
	}
}
