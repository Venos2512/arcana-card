shader_type spatial;
render_mode cull_back, specular_disabled;
// Hand-painted look: vertex colours (baked AO / facet paint) + faint brush streaks + banded toon light.
// COLOR.a < 1 marks emissive paint (mushroom caps, eyes, flames, lane inlay).

uniform float toon : hint_range(0.0, 1.0) = 0.55;
uniform float glow_amount = 1.0;
uniform vec3 glow_color : source_color = vec3(1.0);
uniform float use_glow_color : hint_range(0.0, 1.0) = 0.0;
uniform float brush : hint_range(0.0, 0.3) = 0.1;
uniform vec3 rim_color : source_color = vec3(0.25, 0.9, 0.7);
uniform float rim : hint_range(0.0, 2.0) = 0.25;
uniform float sat : hint_range(0.0, 1.5) = 1.0;
uniform float tint_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D detail_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float detail_mix : hint_range(0.0, 1.0) = 0.0;
uniform float detail_scale = 0.35;
uniform float detail_avg = 0.33;
uniform vec3 detail_axes = vec3(1.0, 1.0, 1.0);

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = COLOR.rgb;
	// brush streaks: elongated noise bands, direction follows the surface
	vec3 an = abs(wnrm);
	vec3 q = wpos * vec3(2.6, 5.5, 2.6);
	if (an.y > 0.7) { q = wpos * vec3(5.5, 2.6, 2.2); }
	float s = vnoise(q) * 0.65 + vnoise(q * 2.3 + 7.0) * 0.35;
	c *= 1.0 + brush * (s - 0.5) * 2.0;
	if (detail_mix > 0.0) {
		vec3 b = an * an;
		b /= (b.x + b.y + b.z);
		vec3 ws = wpos * detail_scale;
		vec3 d = texture(detail_tex, ws.zy * detail_axes.zy).rgb * b.x + texture(detail_tex, ws.xz * detail_axes.xz).rgb * b.y + texture(detail_tex, ws.xy * detail_axes.xy).rgb * b.z;
		float dl = dot(d, vec3(0.299, 0.587, 0.114)) / detail_avg;
		c *= mix(1.0, clamp(dl, 0.35, 1.9), detail_mix);
	}
	c = mix(c, c * tint, tint_amount);
	c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, sat);
	ALBEDO = c * mix(1.0, 0.2, 1.0 - COLOR.a);
	ROUGHNESS = 0.95;
	float g = 1.0 - COLOR.a;
	vec3 ec = mix(COLOR.rgb, glow_color, use_glow_color);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = ec * g * glow_amount + rim_color * fr * rim * 0.35;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float d = clamp(nl * 0.85 + 0.15, 0.0, 1.0);
	float banded = smoothstep(0.12, 0.5, d) * 0.62 + smoothstep(0.55, 0.9, d) * 0.38;
	d = mix(d, banded, toon);
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
}
