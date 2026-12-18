// Sprite quái khi nhảy ra khỏi thẻ (trộn alpha thường). Xem fx_sprite.gdshaderinc.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

#include "res://view/cardfx/fx_sprite.gdshaderinc"

void fragment() {
	vec4 c = sprite_color(UV, CAMERA_POSITION_WORLD, TIME);
	if (c.a < 0.003) discard;
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
