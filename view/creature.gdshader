shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Vật liệu dùng chung cho mô hình 3D lẫn ảnh cắt dự phòng:
// PBR + idle (thở / đung đưa) bằng vertex shader + trồi lên + tan biến + loé + độc + gân Huyết Độc + viền sáng.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool use_albedo_tex = true;
uniform bool use_alpha = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal = false;
uniform float normal_scale = 1.0;
uniform sampler2D rough_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 rough_ch = vec4(0.0, 1.0, 0.0, 0.0);
uniform bool use_rough_tex = false;
uniform float roughness = 0.8;
uniform sampler2D metal_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 metal_ch = vec4(0.0, 0.0, 1.0, 0.0);
uniform bool use_metal_tex = false;
uniform float metallic = 0.0;
uniform sampler2D ao_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 ao_ch = vec4(1.0, 0.0, 0.0, 0.0);
uniform bool use_ao_tex = false;
uniform sampler2D emis_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_emis_tex = false;
uniform vec4 emis_color : source_color = vec4(0.0);
uniform float emis_energy = 1.0;
uniform float base_glow = 0.0;      // tự phát sáng nhẹ để đọc được trong tối
uniform vec2 uv_scale = vec2(1.0);

uniform float model_height = 1.0;
uniform float idle_speed = 1.0;
uniform float sway = 0.02;
uniform float breathe = 0.015;
uniform float phase = 0.0;

uniform float rise : hint_range(0.0, 1.2) = 1.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform vec4 dissolve_color : source_color = vec4(0.9, 0.05, 0.03, 1.0);
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float poison : hint_range(0.0, 1.0) = 0.0;
uniform float venom : hint_range(0.0, 1.0) = 0.0;
uniform float rim : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rim_color : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform float stun : hint_range(0.0, 1.0) = 0.0;
uniform float lock_tint : hint_range(0.0, 1.0) = 0.0;   // đế chạm khắc: không bao giờ bị nhuộm màu hiệu ứng

varying float v_h;
varying vec3 v_obj;
varying vec2 v_uv;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}
float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i + vec3(0, 0, 0)), hash13(i + vec3(1, 0, 0)), f.x),
			mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
			mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	float h = clamp(VERTEX.y / max(model_height, 0.001), 0.0, 1.2);
	v_h = h;
	v_obj = VERTEX;
	v_uv = UV;
	float t = TIME * idle_speed + phase;
	// thở: phình nhẹ theo chiều cao; đung đưa: càng lên cao càng lệch
	VERTEX.y *= 1.0 + breathe * sin(t * 1.7);
	VERTEX.x += sway * sin(t * 1.1 + h * 2.2) * h * model_height;
	VERTEX.z += sway * 0.6 * sin(t * 0.9 + h * 1.5 + 1.3) * h * model_height;
	// choáng: lắc mạnh
	VERTEX.x += stun * 0.04 * sin(TIME * 22.0) * model_height;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec4 alb = albedo_color;
	if (use_albedo_tex) {
		alb *= texture(albedo_tex, uv);
	}
	if (use_alpha) {
		if (alb.a < 0.5) {
			discard;
		}
	}
	// trồi lên từ mặt thẻ: cắt theo chiều cao có viền nhiễu
	float n = fbm(v_obj * 5.0 / max(model_height, 0.2) + vec3(0.0, TIME * 0.6, 0.0));
	float edge = rise * 1.15 * model_height - v_obj.y;
	float rise_edge = 0.0;
	if (rise < 0.999) {
		if (edge + (n - 0.5) * 0.35 * model_height < 0.0) {
			discard;
		}
		rise_edge = smoothstep(0.12 * model_height, 0.0, edge + (n - 0.5) * 0.35 * model_height);
	}
	// tan biến thành tro / máu
	float dn = fbm(v_obj * 7.0 / max(model_height, 0.2) + vec3(3.1, 0.0, 1.7));
	float d_edge = 0.0;
	if (dissolve > 0.001) {
		float th = dissolve * 1.15 - 0.075;
		if (dn < th) {
			discard;
		}
		d_edge = smoothstep(th + 0.1, th, dn);
	}
	vec3 col = alb.rgb;
	// độc: ngả xanh lục, bong bóng
	float bub = smoothstep(0.62, 0.7, fbm(v_obj * 9.0 / max(model_height, 0.2) + vec3(0.0, -TIME * 0.7, 0.0)));
	float unl = 1.0 - lock_tint;
	col = mix(col, col * vec3(0.55, 1.15, 0.45) + vec3(0.0, 0.05, 0.0), poison * 0.55 * unl);
	// gân Huyết Độc: đường ridged noise sáng đỏ, mạch đập
	float vn = fbm(v_obj * 6.5 / max(model_height, 0.2) + vec3(5.0));
	float veins = pow(1.0 - abs(vn * 2.0 - 1.0), 7.0);
	float pulse = 0.65 + 0.35 * sin(TIME * 3.2 + v_obj.y * 4.0);
	vec3 emis = vec3(0.0);
	if (use_emis_tex) {
		emis += texture(emis_tex, uv).rgb * emis_color.rgb * emis_energy;
	} else {
		emis += emis_color.rgb * emis_energy;
	}
	emis += col * base_glow;
	emis += vec3(1.0, 0.04, 0.02) * veins * venom * pulse * 2.6 * unl;
	col = mix(col, col * vec3(1.0, 0.55, 0.5), venom * 0.25 * unl);
	emis += vec3(0.2, 1.0, 0.25) * bub * poison * 0.9 * unl;
	// viền sáng khi chọn / gợi ý
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 5.0);
	emis += rim_color.rgb * fres * rim * 2.2 * unl;
	emis += vec3(1.0, 0.55, 0.2) * rise_edge * 2.2;
	emis += dissolve_color.rgb * d_edge * 3.5;
	col = mix(col, flash_color.rgb, flash * 0.85 * unl);
	emis += flash_color.rgb * flash * 1.2 * unl;
	ALBEDO = col;
	float r = roughness;
	if (use_rough_tex) {
		r *= dot(texture(rough_tex, uv), rough_ch);
	}
	float m = metallic;
	if (use_metal_tex) {
		m *= dot(texture(metal_tex, uv), metal_ch);
	}
	ROUGHNESS = clamp(r, 0.04, 1.0);
	METALLIC = clamp(m, 0.0, 1.0);
	if (use_ao_tex) {
		AO = dot(texture(ao_tex, uv), ao_ch);
		AO_LIGHT_AFFECT = 0.6;
	}
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	EMISSION = emis;
}
