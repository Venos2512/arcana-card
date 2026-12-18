extends RefCounted
## Dữ liệu tĩnh: sinh vật, đặc tính, đột biến, tiến hoá, các đợt kẻ địch.
## Không có node, không có logic luật (luật nằm ở battle.gd).

const LANES := 4
const PLAYER_HP := 12
const ENEMY_HP := 10
const MOON_ROUND := 12

const CREATURES := {
	"tin_do": {"name": "Tín Đồ", "atk": 0, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "0",
		"part": "tấm áo choàng", "flavor": "Kẻ cầu nguyện đầu tiên. Rẻ, nhưng máu của hắn vẫn là máu."},
	"doi": {"name": "Dơi", "atk": 1, "hp": 2, "cost": 1, "innate": ["hut_mau"], "marked": true, "numeral": "I",
		"part": "đôi cánh", "flavor": "Sống nhờ hơi ấm của kẻ khác."},
	"soi": {"name": "Sói", "atk": 3, "hp": 3, "cost": 1, "innate": ["san_moi"], "marked": false, "numeral": "II",
		"part": "bộ nanh", "flavor": "Ngửi thấy vết thương từ xa."},
	"rua": {"name": "Rùa", "atk": 0, "hp": 3, "cost": 0, "innate": ["mai_cung"], "marked": false, "numeral": "III",
		"part": "mai", "flavor": "Chậm chạp, nhưng không ai chạm được lần đầu."},
	"chuot": {"name": "Chuột", "atk": 1, "hp": 1, "cost": 0, "innate": ["sinh_soi"], "marked": false, "numeral": "IV",
		"part": "chiếc đuôi", "flavor": "Chết đi để lại con."},
	"chuot_con": {"name": "Chuột Con", "atk": 0, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "·",
		"part": "thân mình", "token": true, "flavor": "Bé nhỏ và vô hại."},
	"nhen": {"name": "Nhện", "atk": 2, "hp": 4, "cost": 2, "innate": ["to_choang"], "marked": false, "numeral": "V",
		"part": "tám cái chân", "flavor": "Giăng tơ trước khi kẻ thù kịp đến."},
	"qua": {"name": "Quạ", "atk": 1, "hp": 2, "cost": 1, "innate": ["vong_hon"], "marked": false, "numeral": "VI",
		"part": "bộ lông", "flavor": "Linh hồn nó không chịu nằm yên."},
	"hon_qua": {"name": "Hồn Quạ", "atk": 1, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "·",
		"part": "bóng hình", "token": true, "flavor": "Tiếng kêu vọng lại từ cõi khác."},
	"ran": {"name": "Rắn Nọc Độc", "atk": 1, "hp": 2, "cost": 1, "innate": ["noc_doc"], "marked": true, "numeral": "VII",
		"part": "răng nanh", "flavor": "Một vết cắn là đủ."},
	"soi_dich": {"name": "Sói Dịch", "atk": 4, "hp": 5, "cost": 0, "innate": ["lay_dich"], "marked": false, "numeral": "XIII",
		"part": "toàn thân", "token": true, "flavor": "Căn bệnh đã trở thành con thú."},
	"xuong": {"name": "Nô Lệ Xương", "atk": 1, "hp": 2, "cost": 0, "innate": [], "marked": false, "numeral": "XIV",
		"part": "xương sườn", "enemy": true, "flavor": "Bộ xương vẫn còn vâng lời."},
	"cho_muc": {"name": "Chó Săn Mục", "atk": 2, "hp": 2, "cost": 0, "innate": [], "marked": false, "numeral": "XV",
		"part": "hàm", "enemy": true, "flavor": "Sủa không thành tiếng."},
	"gac_mo": {"name": "Kẻ Gác Mộ", "atk": 1, "hp": 5, "cost": 0, "innate": [], "marked": false, "numeral": "XVI",
		"part": "áo giáp", "enemy": true, "flavor": "Đã đứng đây từ trước khi có nghĩa địa."},
	"nu_tu": {"name": "Nữ Tu Câm", "atk": 2, "hp": 3, "cost": 0, "innate": [], "marked": false, "numeral": "XVII",
		"part": "tấm mạng che", "enemy": true, "flavor": "Lời cầu nguyện của bà ta là một nhát dao."},
}

const TRAITS := {
	"hut_mau": {"name": "Hút Máu", "text": "Khi đòn đánh gây sát thương: hồi 1 máu cho Triệu Hồi Sư của bạn (tối đa 12)."},
	"noc_doc": {"name": "Nọc Độc", "text": "Sát thương đòn đánh gây Trúng Độc (2 lượt), lên cả sinh vật lẫn Triệu Hồi Sư."},
	"huyet_doc": {"name": "Huyết Độc", "text": "Đòn đánh gây Trúng Độc. Mỗi điểm sát thương do ĐỘC gây ra hồi 1 máu cho Triệu Hồi Sư của bạn (không hồi từ đòn đánh).", "mutation": true},
	"san_moi": {"name": "Săn Mồi", "text": "+1 công khi đánh sinh vật đã bị thương (máu thấp hơn tối đa)."},
	"mai_cung": {"name": "Mai Cứng", "text": "Đòn đánh đầu tiên trúng vào nó bị chặn hoàn toàn (mỗi lần triệu hồi)."},
	"sinh_soi": {"name": "Sinh Sôi", "text": "Khi bị hiến tế: sinh ra Chuột Con 0/1 nếu còn chỗ trống."},
	"to_choang": {"name": "Tơ Choáng", "text": "Một lần: sinh vật đối diện lúc vào bàn (hoặc kẻ đầu tiên đến đối diện sau đó) mất đòn đánh kế tiếp."},
	"vong_hon": {"name": "Vong Hồn", "text": "Khi chết hoặc bị hiến tế: triệu hồi hai Hồn Quạ 1/1."},
	"lay_dich": {"name": "Lây Dịch", "text": "Khi đòn đánh gây sát thương: sinh vật địch ở hai làn kề bên cũng bị Trúng Độc."},
}

const STATUS := {
	"trung_doc": {"name": "Trúng Độc", "text": "Đầu lượt của phe nạn nhân: mất 1 máu, thời hạn giảm 1. Gây lại thì làm mới về 2, không cộng dồn. Bỏ qua Mai Cứng."},
	"choang": {"name": "Choáng", "text": "Mất đòn đánh kế tiếp."},
}

## Cặp tương thích -> đột biến.
const MUTATION_PAIR := ["hut_mau", "noc_doc"]
const MUTATION_ID := "huyet_doc"
const MUTATION_HINT := "Máu và nọc hoà làm một. Chiếc nanh sẽ rỉ ra thứ độc biết nuôi chủ nhân."

## Tiến hoá: sinh vật gốc + đột biến -> dạng mới.
const EVOLUTIONS := {
	"soi": {"needs": "huyet_doc", "to": "soi_dich", "replaces": "san_moi"},
}

const ENEMIES := {
	0: {"name": "Kẻ Giữ Nến", "title": "Người canh giữ ngọn nến cuối cùng", "portrait": "portrait_1"},
	1: {"name": "Giám Mục Dịch", "title": "Kẻ rao giảng căn bệnh", "portrait": "portrait_2"},
}

## Các đợt kẻ địch: scripted[turn-1] = danh sách {lane (0-3), id}. Hết kịch bản thì bốc từ pool (theo seed).
## Lane ở đây 0-based (làn 1..4 = 0..3).
const WAVES := {
	0: {
		"scripted": [
			[{"lane": 0, "id": "xuong"}],
			[{"lane": 3, "id": "xuong"}, {"lane": 1, "id": "cho_muc"}],
			[{"lane": 2, "id": "cho_muc"}],
			[{"lane": 0, "id": "nu_tu"}, {"lane": 3, "id": "xuong"}],
			[{"lane": 1, "id": "cho_muc"}, {"lane": 2, "id": "xuong"}],
		],
		"pool": ["xuong", "xuong", "cho_muc", "cho_muc", "nu_tu", "gac_mo"],
	},
	1: {
		"scripted": [
			[{"lane": 0, "id": "gac_mo"}, {"lane": 3, "id": "gac_mo"}],
			[{"lane": 1, "id": "gac_mo"}, {"lane": 2, "id": "gac_mo"}],
			[{"lane": 0, "id": "nu_tu"}, {"lane": 3, "id": "nu_tu"}],
			[{"lane": 1, "id": "nu_tu"}, {"lane": 2, "id": "nu_tu"}],
			[{"lane": 0, "id": "cho_muc"}, {"lane": 3, "id": "cho_muc"}],
		],
		"pool": ["cho_muc", "nu_tu", "nu_tu", "gac_mo", "gac_mo"],
	},
}

const REWARD_POOL := ["doi", "soi", "rua", "chuot", "nhen", "qua"]

static func creature(id: String) -> Dictionary:
	return CREATURES[id]

static func cname(id: String) -> String:
	return CREATURES[id]["name"] if CREATURES.has(id) else id

static func tname(id: String) -> String:
	if TRAITS.has(id):
		return TRAITS[id]["name"]
	if STATUS.has(id):
		return STATUS[id]["name"]
	return id
