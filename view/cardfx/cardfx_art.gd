extends RefCounted
## Procedural textures for the card FX (replaces the helpers the old view/art.gd provided).

static var _cache := {}

## Card back: res://assets/art/ui/card_back.png if it exists, else a plain dark gradient.
static func card_back_tex() -> Texture2D:
	if _cache.has("back"):
		return _cache["back"]
	var t: Texture2D = null
	if ResourceLoader.exists("res://assets/art/ui/card_back.png"):
		t = load("res://assets/art/ui/card_back.png")
	else:
		var g := Gradient.new()
		g.set_color(0, Color(0.22, 0.13, 0.3))
		g.set_color(1, Color(0.08, 0.05, 0.12))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 256
		gt.height = 384
		t = gt
	_cache["back"] = t
	return t


static func radial_tex(key: String, inner: Color, outer: Color, _power: float = 1.5, size: int = 128) -> Texture2D:
	var k := "r_" + key
	if _cache.has(k):
		return _cache[k]
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = size
	gt.height = size
	_cache[k] = gt
	return gt
