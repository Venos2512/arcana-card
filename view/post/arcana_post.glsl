#[compute]
#version 450
// Hậu kỳ Arcana (chạy sau vật trong suốt, trước tonemap/glow của Godot, buffer màu HDR tuyến tính):
//   sóng xung kích méo hình tại một điểm màn hình, zoom blur xuyên tâm, tách màu (chromatic aberration),
//   vignette, hạt phim. Mọi cường độ = 0 thì không tốn gì ngoài một lần chép.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2D color_image;
layout(set = 1, binding = 0) uniform sampler2D src;

layout(push_constant, std430) uniform Params {
	vec2 raster_size;
	vec2 center;          // UV màn hình của tâm hiệu ứng (gốc trên-trái)
	float time;
	float aberration;     // tách màu nền (luôn có) + xung
	float zoom_blur;      // 0..1
	float shock_radius;   // theo chiều cao màn hình
	float shock_strength; // độ méo, theo chiều cao màn hình
	float shock_width;
	float vignette;
	float vignette_soft;
	float grain;
	float aspect;
	float pad0;
	float pad1;
} p;

float hash12(vec2 q) {
	vec3 q3 = fract(vec3(q.xyx) * 0.1031);
	q3 += dot(q3, q3.yzx + 33.33);
	return fract((q3.x + q3.y) * q3.z);
}

void main() {
	ivec2 pix = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = ivec2(p.raster_size);
	if (pix.x >= size.x || pix.y >= size.y) return;
	vec2 uv = (vec2(pix) + 0.5) / p.raster_size;

	// khoảng cách tới tâm, hiệu chỉnh tỉ lệ khung
	vec2 d = uv - p.center;
	vec2 da = vec2(d.x * p.aspect, d.y);
	float r = length(da);
	vec2 dir = r > 1e-5 ? da / r : vec2(0.0);

	// ---- sóng xung kích: đẩy điểm ảnh ra ngoài quanh vòng bán kính shock_radius
	float shock = 0.0;
	if (p.shock_strength > 1e-4) {
		float x = (r - p.shock_radius) / max(p.shock_width, 1e-4);
		shock = exp(-x * x) * p.shock_strength;
		float s = x * shock;                       // lệch dấu hai bên vòng -> cảm giác khúc xạ
		uv -= vec2(dir.x / p.aspect, dir.y) * s;
	}

	// ---- zoom blur xuyên tâm + tách màu
	vec2 to_c = uv - p.center;
	float ab = p.aberration * (0.25 + dot(d, d) * 2.0) + shock * 0.6;
	vec3 col = vec3(0.0);
	int taps = p.zoom_blur > 0.001 ? 10 : 1;
	float jitter = hash12(vec2(pix) + p.time * 61.0);
	for (int i = 0; i < taps; i++) {
		float k = taps > 1 ? (float(i) + jitter) / float(taps) : 0.0;
		vec2 u = uv - to_c * k * p.zoom_blur * 0.12;
		vec2 off = to_c * ab;
		col.r += textureLod(src, u + off, 0.0).r;
		col.g += textureLod(src, u, 0.0).g;
		col.b += textureLod(src, u - off, 0.0).b;
	}
	col /= float(taps);

	// sáng nhẹ trên vòng sóng
	col += vec3(0.3, 0.9, 0.7) * shock * 1.5;

	// ---- vignette
	if (p.vignette > 0.0) {
		vec2 v = (uv - 0.5) * vec2(p.aspect, 1.0) / max(p.aspect, 1.0);
		float vig = smoothstep(0.8, 0.8 - p.vignette_soft, length(v) * 1.25);
		col *= mix(1.0, vig, p.vignette);
	}

	// ---- hạt phim (theo độ sáng, nhẹ ở vùng tối để không bẩn)
	if (p.grain > 0.0) {
		float g = hash12(vec2(pix) * 1.3 + fract(p.time * 7.13) * 400.0) - 0.5;
		float l = dot(col, vec3(0.3, 0.59, 0.11));
		col += g * p.grain * (0.15 + 0.85 * sqrt(clamp(l, 0.0, 1.0)));
	}

	float a = textureLod(src, (vec2(pix) + 0.5) / p.raster_size, 0.0).a;
	imageStore(color_image, pix, vec4(max(col, vec3(0.0)), a));
}
