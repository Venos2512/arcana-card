extends RefCounted
## Static data: creatures, traits, mutations, evolutions, enemy waves.
## No nodes and no rules logic (the rules live in battle.gd).

const LANES := 4
const PLAYER_HP := 12
const ENEMY_HP := 10
const MOON_ROUND := 12

const CREATURES := {
	"acolyte": {"name": "Tín Đồ", "atk": 0, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "0",
		"part": "tấm áo choàng", "flavor": "Kẻ cầu nguyện đầu tiên. Rẻ, nhưng máu của hắn vẫn là máu."},
	"bat": {"name": "Dơi", "atk": 1, "hp": 2, "cost": 1, "innate": ["lifesteal"], "marked": true, "numeral": "I",
		"part": "đôi cánh", "flavor": "Sống nhờ hơi ấm của kẻ khác."},
	"wolf": {"name": "Sói", "atk": 3, "hp": 3, "cost": 1, "innate": ["predator"], "marked": false, "numeral": "II",
		"part": "bộ nanh", "flavor": "Ngửi thấy vết thương từ xa."},
	"turtle": {"name": "Rùa", "atk": 0, "hp": 3, "cost": 0, "innate": ["hard_shell"], "marked": false, "numeral": "III",
		"part": "mai", "flavor": "Chậm chạp, nhưng không ai chạm được lần đầu."},
	"rat": {"name": "Chuột", "atk": 1, "hp": 1, "cost": 0, "innate": ["breed"], "marked": false, "numeral": "IV",
		"part": "chiếc đuôi", "flavor": "Chết đi để lại con."},
	"rat_pup": {"name": "Chuột Con", "atk": 0, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "·",
		"part": "thân mình", "token": true, "flavor": "Bé nhỏ và vô hại."},
	"spider": {"name": "Nhện", "atk": 2, "hp": 4, "cost": 2, "innate": ["stun_web"], "marked": false, "numeral": "V",
		"part": "tám cái chân", "flavor": "Giăng tơ trước khi kẻ thù kịp đến."},
	"crow": {"name": "Quạ", "atk": 1, "hp": 2, "cost": 1, "innate": ["haunt"], "marked": false, "numeral": "VI",
		"part": "bộ lông", "flavor": "Linh hồn nó không chịu nằm yên."},
	"crow_spirit": {"name": "Hồn Quạ", "atk": 1, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "·",
		"part": "bóng hình", "token": true, "flavor": "Tiếng kêu vọng lại từ cõi khác."},
	"viper": {"name": "Rắn Nọc Độc", "atk": 1, "hp": 2, "cost": 1, "innate": ["venom"], "marked": true, "numeral": "VII",
		"part": "răng nanh", "flavor": "Một vết cắn là đủ."},
	"plague_wolf": {"name": "Sói Dịch", "atk": 4, "hp": 5, "cost": 0, "innate": ["contagion"], "marked": false, "numeral": "XIII",
		"part": "toàn thân", "token": true, "flavor": "Căn bệnh đã trở thành con thú."},
	"bone_thrall": {"name": "Nô Lệ Xương", "atk": 1, "hp": 2, "cost": 0, "innate": [], "marked": false, "numeral": "XIV",
		"part": "xương sườn", "enemy": true, "flavor": "Bộ xương vẫn còn vâng lời."},
	"rot_hound": {"name": "Chó Săn Mục", "atk": 2, "hp": 2, "cost": 0, "innate": [], "marked": false, "numeral": "XV",
		"part": "hàm", "enemy": true, "flavor": "Sủa không thành tiếng."},
	"grave_warden": {"name": "Kẻ Gác Mộ", "atk": 1, "hp": 5, "cost": 0, "innate": [], "marked": false, "numeral": "XVI",
		"part": "áo giáp", "enemy": true, "flavor": "Đã đứng đây từ trước khi có nghĩa địa."},
	"mute_nun": {"name": "Nữ Tu Câm", "atk": 2, "hp": 3, "cost": 0, "innate": [], "marked": false, "numeral": "XVII",
		"part": "tấm mạng che", "enemy": true, "flavor": "Lời cầu nguyện của bà ta là một nhát dao."},
	# ---- Phase 1 (docs/DESIGN.md section 7). rarity: common, rare, ancient. hp_cost: Blood Price (paid with the summoner's HP).
	"ant": {"name": "Kiến", "atk": 1, "hp": 1, "cost": 0, "innate": ["swarm"], "marked": false, "numeral": "XVIII",
		"part": "hàm kìm", "rarity": "common", "flavor": "Một con thì nhỏ. Cả tổ thì không."},
	"moth": {"name": "Thiêu Thân", "atk": 1, "hp": 1, "cost": 0, "innate": ["moth"], "marked": false, "numeral": "XIX",
		"part": "đôi cánh bụi", "rarity": "common", "flavor": "Nó biết ngọn lửa sẽ giết nó. Nó vẫn bay tới."},
	"root_worm": {"name": "Giun Rễ", "atk": 0, "hp": 2, "cost": 0, "innate": ["burrow"], "marked": false, "numeral": "XX",
		"part": "đốt thân", "rarity": "common", "flavor": "Đất mềm dưới bàn tế là nhà của nó."},
	"toad": {"name": "Cóc", "atk": 1, "hp": 3, "cost": 1, "innate": ["toxic_skin"], "marked": false, "numeral": "XXI",
		"part": "lớp da sần", "rarity": "common", "flavor": "Cắn nó một lần, nhớ nó cả đời."},
	"goat": {"name": "Dê Tế", "atk": 0, "hp": 2, "cost": 0, "innate": ["devoted"], "marked": false, "numeral": "XXII",
		"part": "cặp sừng", "rarity": "rare", "flavor": "Sinh ra để nằm trên bàn thờ."},
	"black_cat": {"name": "Mèo Đen", "atk": 2, "hp": 3, "cost": 1, "innate": ["nine_lives"], "marked": false, "numeral": "XXIII",
		"part": "đôi mắt", "rarity": "rare", "flavor": "Chết chín lần vẫn chưa đủ."},
	"root_stag": {"name": "Nai Rễ", "atk": 2, "hp": 4, "cost": 2, "innate": ["root_antlers", "take_root"], "marked": false, "numeral": "XXIV",
		"part": "gạc rễ", "rarity": "rare", "flavor": "Đứng yên đủ lâu, rễ mọc ra từ móng."},
	"owl": {"name": "Cú Mèo", "atk": 2, "hp": 2, "cost": 0, "hp_cost": 4, "innate": ["devour"], "marked": false, "numeral": "XXV",
		"part": "cặp mắt tròn", "rarity": "rare", "flavor": "Nó nuốt cả tiếng kêu cuối cùng."},
	"cave_bear": {"name": "Gấu Hang", "atk": 4, "hp": 6, "cost": 3, "innate": ["guardian"], "marked": false, "numeral": "XXVI",
		"part": "tấm lưng", "rarity": "ancient", "flavor": "Hang này là của nó trước khi có người."},
	"flying_head": {"name": "Ma Lai", "atk": 3, "hp": 3, "cost": 0, "hp_cost": 6, "innate": ["lifesteal", "corpse_burst"], "marked": false, "numeral": "XXVII",
		"part": "cái đầu lìa", "rarity": "ancient", "flavor": "Đêm xuống, đầu nó rời thân đi tìm máu."},
	"river_serpent": {"name": "Thuồng Luồng", "atk": 4, "hp": 6, "cost": 3, "innate": ["hard_shell"], "marked": false, "numeral": "XXVIII",
		"part": "vảy lưng", "rarity": "ancient", "flavor": "Nước ngầm dưới hang chảy theo nhịp thở của nó."},
	# ---- Phase 2: evolved forms (cost = cost of the base species while the evolved card sits in the deck)
	"shadow_wolf": {"name": "Sói Bóng", "atk": 4, "hp": 3, "cost": 1, "innate": ["predator"], "marked": false, "numeral": "XXIX",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Chỉ còn lại ánh mắt và cái bóng."},
	"spider_queen": {"name": "Nhện Chúa", "atk": 3, "hp": 5, "cost": 2, "innate": ["stun_web", "spider_nest"], "marked": false, "numeral": "XXX",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Cả hang đá là mạng của nó."},
	"nest_turtle": {"name": "Rùa Tổ", "atk": 1, "hp": 5, "cost": 0, "innate": ["hard_shell", "shell_regrowth"], "marked": false, "numeral": "XXXI",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Trên mai nó, cả một đàn chuột sinh sống."},
	"funeral_crow": {"name": "Quạ Tang", "atk": 2, "hp": 3, "cost": 1, "innate": ["haunt", "funeral"], "marked": false, "numeral": "XXXII",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Nó đến dự mọi đám tang, kể cả của chính nó."},
	"rat_king": {"name": "Chuột Chúa", "atk": 2, "hp": 3, "cost": 0, "innate": ["breed", "rat_king"], "marked": false, "numeral": "XXXIII",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Vương miện của nó làm bằng đuôi của con cháu."},
	"spiderling": {"name": "Nhện Con", "atk": 1, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "·",
		"part": "thân mình", "token": true, "flavor": "Trăm con, một ý."},
	# ---- Phase 4: act 2-3 enemies and elites
	"zombie": {"name": "Thây Ma", "atk": 2, "hp": 3, "cost": 0, "innate": [], "marked": false, "numeral": "XXXIV",
		"part": "lồng ngực", "enemy": true, "flavor": "Đã chết, nhưng chưa ai báo cho nó."},
	"crypt_bat": {"name": "Dơi Mộ", "atk": 1, "hp": 2, "cost": 0, "innate": [], "marked": false, "numeral": "XXXV",
		"part": "đôi cánh rách", "enemy": true, "flavor": "Treo ngược trên vòm hầm mộ hàng trăm năm."},
	"root_shade": {"name": "Bóng Rễ", "atk": 2, "hp": 2, "cost": 0, "innate": [], "marked": false, "numeral": "XXXVI",
		"part": "mũi rễ", "enemy": true, "flavor": "Rễ cây biết đâm."},
	"wood_golem": {"name": "Người Gỗ", "atk": 2, "hp": 4, "cost": 0, "innate": [], "marked": false, "numeral": "XXXVII",
		"part": "thân gỗ", "enemy": true, "flavor": "Đẽo từ thân cây đã nuốt một người."},
	"wax_priest": {"name": "Thầy Tế Sáp", "atk": 2, "hp": 5, "cost": 0, "innate": ["kindle"], "marked": false, "numeral": "XXXVIII",
		"part": "bàn tay sáp", "enemy": true, "elite": true, "flavor": "Sáp chảy từ tay hắn không bao giờ nguội."},
	"maggot_mother": {"name": "Mẹ Giòi", "atk": 1, "hp": 5, "cost": 0, "innate": ["brood"], "marked": false, "numeral": "XXXIX",
		"part": "cái bụng", "enemy": true, "elite": true, "flavor": "Nó không đánh. Nó đẻ."},
	"root_beast": {"name": "Thú Rễ", "atk": 3, "hp": 6, "cost": 0, "innate": ["guardian"], "marked": false, "numeral": "XL",
		"part": "bộ giáp rễ", "enemy": true, "elite": true, "flavor": "Rễ cây mọc thành hình một con thú để bảo vệ cây."},
	"maggot": {"name": "Giòi", "atk": 1, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "·",
		"part": "thân mềm", "enemy": true, "token": true, "flavor": "Đói."},
}

## New phase 1 creatures (used by the prototype: test deck and rewards).
const NEW_CREATURES := ["ant", "moth", "root_worm", "toad", "goat", "black_cat", "root_stag", "owl",
	"cave_bear", "flying_head", "river_serpent"]

## Ritual tiles (terrain). Act 1: Candle, Altar, Holy Ground, Pillar.
## hp: physical tiles (Candle, Altar, Pillar, Thorns) can be destroyed. Such a tile on an empty cell is a
## soft wall: it stops attacks that travel down its lane and takes the damage (see battle_grid._attack).
## Tiles without hp (Holy Ground, Grave, Darkness, Root Link, High Ground) are ground effects: attacks pass over them.
const TILES := {
	"candle": {"name": "Nến", "short": "Nến", "hp": 1, "text": "Sinh vật đứng kề (trên/dưới/trái/phải) được +1 công, cả hai phe. Sinh vật bước lên ô này làm nến tắt."},
	"altar": {"name": "Bàn Thờ", "short": "Bàn Thờ", "hp": 3, "text": "Vật hiến tế đứng trên ô này cho 2 máu thay vì 1."},
	"holy_ground": {"name": "Đất Thánh", "short": "Đất Thánh", "text": "Kẻ địch không bước vào được ô này."},
	"pillar": {"name": "Cột Đá", "short": "Cột Đá", "hp": 3, "text": "Không ai đứng được. Chặn mọi đòn đánh đi qua, kể cả Bay."},
}
const TERRAIN_SETS := {0: ["candle", "altar", "holy_ground", "pillar"],
	1: ["grave", "darkness", "root_link", "thorns"],
	2: ["high_ground", "flood", "root_growth", "candle", "altar", "pillar", "grave", "darkness", "thorns"]}

const TRAITS := {
	"lifesteal": {"name": "Hút Máu", "text": "Khi đòn đánh gây sát thương: hồi 1 máu cho Triệu Hồi Sư của bạn (tối đa 12)."},
	"venom": {"name": "Nọc Độc", "text": "Sát thương đòn đánh gây Trúng Độc (2 lượt), lên cả sinh vật lẫn Triệu Hồi Sư."},
	"blood_venom": {"name": "Huyết Độc", "text": "Đòn đánh gây Trúng Độc. Mỗi điểm sát thương do ĐỘC gây ra hồi 1 máu cho Triệu Hồi Sư của bạn (không hồi từ đòn đánh).", "mutation": true},
	"predator": {"name": "Săn Mồi", "text": "+1 công khi đánh sinh vật đã bị thương (máu thấp hơn tối đa)."},
	"hard_shell": {"name": "Mai Cứng", "text": "Đòn đánh đầu tiên trúng vào nó bị chặn hoàn toàn (mỗi lần triệu hồi)."},
	"breed": {"name": "Sinh Sôi", "text": "Khi bị hiến tế: sinh ra Chuột Con 0/1 nếu còn chỗ trống."},
	"stun_web": {"name": "Tơ Choáng", "text": "Một lần: sinh vật đối diện lúc vào bàn (hoặc kẻ đầu tiên đến đối diện sau đó) mất đòn đánh kế tiếp."},
	"haunt": {"name": "Vong Hồn", "text": "Khi chết hoặc bị hiến tế: triệu hồi hai Hồn Quạ 1/1."},
	"contagion": {"name": "Lây Dịch", "text": "Khi đòn đánh gây sát thương: sinh vật địch ở hai làn kề bên cũng bị Trúng Độc."},
	"swarm": {"name": "Bầy Đàn", "text": "+1 công cho mỗi đồng minh đứng kề cũng có Bầy Đàn."},
	"guardian": {"name": "Che Chắn", "text": "Đòn đánh nhắm vào đồng minh ở ô kề trái/phải chuyển sang nó."},
	"devoted": {"name": "Hiến Thân", "text": "Khi bị hiến tế: cho 2 máu thay vì 1."},
	"nine_lives": {"name": "Chín Mạng", "text": "Khi chết hoặc bị hiến tế: thẻ trở về tay, máu tối đa -1 đến hết trận. Máu tối đa về 0 thì mất hẳn."},
	"toxic_skin": {"name": "Da Độc", "text": "Kẻ đánh trúng nó bị Trúng Độc."},
	"moth": {"name": "Thiêu Thân", "text": "Đứng kề Nến được +2 công (thay vì +1)."},
	"burrow": {"name": "Đào Hang", "text": "Mỗi lượt di chuyển 1 lần miễn phí (không tính lượt di chuyển), tới ô kề hoặc ô trống bất kỳ cùng làn."},
	"take_root": {"name": "Bén Rễ", "text": "Đầu lượt, nếu lượt trước không di chuyển: +1 máu tối đa (tối đa +3 mỗi trận)."},
	"root_antlers": {"name": "Gạc Rễ", "text": "Yểm Trợ của nó cho đồng minh đứng ngay phía trước là +2."},
	"devour": {"name": "Hấp Thụ", "text": "Khi đồng minh đứng kề bị hiến tế: +1 công đến hết trận."},
	"corpse_burst": {"name": "Nổ Xác", "text": "Khi chết (không tính hiến tế): gây 1 sát thương lên mọi kẻ địch đứng kề."},
	# ---- new mutations (phase 2)
	"venom_web": {"name": "Tơ Độc", "text": "Có Tơ Choáng; tơ gây thêm Trúng Độc và giăng lại sau mỗi 3 lượt.", "mutation": true},
	"stone_nest": {"name": "Tổ Đá", "text": "Có Mai Cứng. Mỗi lần Mai Cứng chặn đòn: sinh Chuột Con ở ô kề trống.", "mutation": true},
	"hungry_ghost": {"name": "Hồn Đói", "text": "Có Vong Hồn. Hồn sinh ra mang Hút Máu.", "mutation": true},
	"ambush": {"name": "Rình Rập", "text": "+2 công khi đánh kẻ địch đang Choáng hoặc Trúng Độc.", "mutation": true},
	"brood_swarm": {"name": "Mẫu Bầy", "text": "Có Sinh Sôi. Chuột Con sinh ra mang Bầy Đàn.", "mutation": true},
	"fire_soul": {"name": "Hồn Lửa", "text": "Khi chết hoặc bị hiến tế: để lại Nến đang cháy ở ô của nó.", "mutation": true},
	# ---- traits only gained through evolution
	"spider_nest": {"name": "Ổ Nhện", "text": "Khi vào bàn: sinh 2 Nhện Con 1/1 ở ô trống gần nhất.", "evo_only": true},
	"shell_regrowth": {"name": "Mai Tái Sinh", "text": "Mai Cứng hồi lại đầu mỗi lượt của bạn.", "evo_only": true},
	"funeral": {"name": "Tang Lễ", "text": "Vong Hồn sinh 3 Hồn thay vì 2.", "evo_only": true},
	"rat_king": {"name": "Chúa Đàn", "text": "Đầu lượt của bạn: sinh Chuột Con ở ô trống gần nhất.", "evo_only": true},
	# ---- elite traits
	"kindle": {"name": "Thắp Sáng", "text": "Đầu lượt địch: thắp Nến ở một ô trống kề nó.", "evo_only": true},
	"brood": {"name": "Ấp Trứng", "text": "Đầu lượt địch (lượt chẵn): sinh Giòi 1/1 ở ô ngay sau nó nếu trống, tối đa 3 con.", "evo_only": true},
}

const STATUS := {
	"poisoned": {"name": "Trúng Độc", "text": "Đầu lượt của phe nạn nhân: mất 1 máu, thời hạn giảm 1. Gây lại thì làm mới về 2, không cộng dồn. Bỏ qua Mai Cứng."},
	"stunned": {"name": "Choáng", "text": "Mất đòn đánh kế tiếp."},
}

## Compatible pair -> mutation.
const MUTATION_PAIR := ["lifesteal", "venom"]
const MUTATION_ID := "blood_venom"
const MUTATION_HINT := "Máu và nọc hoà làm một. Chiếc nanh sẽ rỉ ra thứ độc biết nuôi chủ nhân."

## Evolution: base creature + mutation -> new form.
const EVOLUTIONS := {
	"wolf": {"needs": "blood_venom", "to": "plague_wolf", "replaces": "predator"},
}

const ENEMIES := {
	0: {"name": "Kẻ Giữ Nến", "title": "Người canh giữ ngọn nến cuối cùng", "portrait": "portrait_1"},
	1: {"name": "Giám Mục Dịch", "title": "Kẻ rao giảng căn bệnh", "portrait": "portrait_2"},
}

## Enemy waves: scripted[turn-1] = list of {lane (0-3), id}. When the script runs out, draw from pool (seeded).
## Lanes here are 0-based (lanes 1..4 = 0..3).
const WAVES := {
	0: {
		"scripted": [
			[{"lane": 0, "id": "bone_thrall"}],
			[{"lane": 3, "id": "bone_thrall"}, {"lane": 1, "id": "rot_hound"}],
			[{"lane": 2, "id": "rot_hound"}],
			[{"lane": 0, "id": "mute_nun"}, {"lane": 3, "id": "bone_thrall"}],
			[{"lane": 1, "id": "rot_hound"}, {"lane": 2, "id": "bone_thrall"}],
		],
		"pool": ["bone_thrall", "bone_thrall", "rot_hound", "rot_hound", "mute_nun", "grave_warden"],
	},
	1: {
		"scripted": [
			[{"lane": 0, "id": "grave_warden"}, {"lane": 3, "id": "grave_warden"}],
			[{"lane": 1, "id": "grave_warden"}, {"lane": 2, "id": "grave_warden"}],
			[{"lane": 0, "id": "mute_nun"}, {"lane": 3, "id": "mute_nun"}],
			[{"lane": 1, "id": "mute_nun"}, {"lane": 2, "id": "mute_nun"}],
			[{"lane": 0, "id": "rot_hound"}, {"lane": 3, "id": "rot_hound"}],
		],
		"pool": ["rot_hound", "mute_nun", "mute_nun", "grave_warden", "grave_warden"],
	},
}

const REWARD_POOL := ["bat", "wolf", "turtle", "rat", "spider", "crow"]

# =============================================================== Phase 2: mutations, pacts, evolutions

## Mutation: trait pair -> mutation. rite = Ritual Price condition (fixed per mutation).
const MUTATIONS := {
	"blood_venom": {"pair": ["lifesteal", "venom"], "part": "nanh", "hint": MUTATION_HINT,
		"rite": "poisoned", "rite_text": "Một vật hiến tế đang Trúng Độc."},
	"venom_web": {"pair": ["stun_web", "venom"], "part": "tơ", "hint": "Sợi tơ thấm nọc. Kẻ sa lưới sẽ không tỉnh lại nguyên vẹn.",
		"rite": "same_row", "rite_text": "Các vật hiến tế đứng cùng một hàng."},
	"stone_nest": {"pair": ["hard_shell", "breed"], "part": "mai", "hint": "Một cái mai đủ rộng để làm tổ.",
		"rite": "rat", "rite_text": "Một vật hiến tế là Chuột hoặc Chuột Con."},
	"hungry_ghost": {"pair": ["haunt", "lifesteal"], "part": "lông", "hint": "Linh hồn cũng biết khát.",
		"rite": "ghost", "rite_text": "Một vật hiến tế là Hồn."},
	"ambush": {"pair": ["predator", "stun_web"], "part": "mắt", "hint": "Thợ săn kiên nhẫn nhất là kẻ chờ con mồi sa lưới.",
		"rite": "alone", "rite_text": "Triệu hồi vào ô không có đồng minh đứng kề."},
	"brood_swarm": {"pair": ["swarm", "breed"], "part": "bụng", "hint": "Đàn con sinh ra đã biết đứng cạnh nhau.",
		"rite": "pack", "rite_text": "Một vật hiến tế có Bầy Đàn."},
	"fire_soul": {"pair": ["moth", "haunt"], "part": "tro", "hint": "Linh hồn lao vào lửa, và trở thành lửa.",
		"rite": "candle", "rite_text": "Triệu hồi vào ô kề Nến đang cháy."},
}

## Pacts taken when gaining a mutation or an evolution.
const PACTS := {
	"blood": {"name": "Giá Máu", "text": "+1 máu hiến tế khi triệu hồi (từ lần sau). Chỉ số giữ nguyên."},
	"flesh": {"name": "Giá Xác", "text": "-1 công và -1 máu ngay lập tức (tối thiểu 0 công / 1 máu). Giá giữ nguyên."},
	"ritual": {"name": "Giá Nghi Lễ", "text": "Giữ nguyên giá và chỉ số, nhưng khi triệu hồi phải đúng điều kiện; thiếu thì trả thêm 2 máu hiến tế."},
}
const MAX_COST := 4

## Evolution (grid board): base species + mutation -> new form once the milestone is reached.
## trigger: poison (its poison deals damage) | kills | stuns | blocks | hits | turns
const EVO := [
	{"from": "wolf", "needs": "blood_venom", "to": "plague_wolf", "trigger": "poison", "count": 1},
	{"from": "wolf", "needs": "ambush", "to": "shadow_wolf", "trigger": "kills", "count": 2},
	{"from": "spider", "needs": "venom_web", "to": "spider_queen", "trigger": "stuns", "count": 2},
	{"from": "turtle", "needs": "stone_nest", "to": "nest_turtle", "trigger": "blocks", "count": 1},
	{"from": "crow", "needs": "hungry_ghost", "to": "funeral_crow", "trigger": "hits", "count": 3},
	{"from": "rat", "needs": "brood_swarm", "to": "rat_king", "trigger": "turns", "count": 3},
]
const EVO_TRIGGER_TEXT := {"poison": "độc của nó gây sát thương %d lần", "kills": "hạ %d kẻ địch", "stuns": "làm choáng %d kẻ địch",
	"blocks": "Mai Cứng chặn %d đòn", "hits": "đánh trúng %d lần", "turns": "sống qua %d lượt"}

static func evo_for(id: String, slots: Array) -> Dictionary:
	for e in EVO:
		if e["from"] == id and e["needs"] in slots:
			return e
	return {}

# =============================================================== Phase 4: spell cards

## target: empty (empty cell in rows 1-4) | own_cell (your empty cell without a Blood Mark) | enemy | own_unit
##         | two_own (2 of your creatures) | mid (middle-row cell without an enemy) | two_empty | none
const SPELLS := {
	"light_candle": {"name": "Thắp Nến", "cost": 0, "target": "empty", "rarity": "common", "numeral": "Ⅰ′",
		"text": "Đặt Nến đang cháy lên một ô trống (vĩnh viễn)."},
	"blood_offering": {"name": "Máu Hiến", "cost": 0, "hp_cost": 2, "target": "own_cell", "rarity": "common", "numeral": "Ⅱ′",
		"text": "Triệu Hồi Sư mất 2 máu, đặt Vết Máu lên một ô của bạn."},
	"minor_curse": {"name": "Lời Nguyền Ngắn", "cost": 1, "target": "enemy", "rarity": "common", "numeral": "Ⅲ′",
		"text": "Một kẻ địch bị Trúng Độc."},
	"body_swap": {"name": "Thay Xác", "cost": 1, "target": "two_own", "rarity": "common", "numeral": "Ⅳ′",
		"text": "Đổi chỗ hai sinh vật của bạn (không tính lượt di chuyển)."},
	"salt_ground": {"name": "Rải Muối", "cost": 1, "target": "mid", "rarity": "rare", "numeral": "Ⅴ′",
		"text": "Biến một ô hàng giữa thành Đất Thánh trong 3 lượt."},
	"dig_grave": {"name": "Đào Huyệt", "cost": 1, "target": "empty", "rarity": "rare", "numeral": "Ⅵ′",
		"text": "Đặt Huyệt Mộ lên một ô trống trong 3 lượt."},
	"raise_pillar": {"name": "Dựng Cột", "cost": 1, "target": "empty", "rarity": "rare", "numeral": "Ⅶ′",
		"text": "Dựng Cột Đá (3 máu) lên một ô trống, tồn tại đến khi bị phá."},
	"fleeting_mark": {"name": "Khắc Tạm", "cost": 1, "target": "own_unit", "rarity": "rare", "numeral": "Ⅷ′",
		"text": "Một sinh vật của bạn có Dấu đến hết lượt (truyền được đặc tính khi bị hiến)."},
	"link_roots": {"name": "Nối Mạch", "cost": 2, "target": "two_empty", "rarity": "ancient", "numeral": "Ⅸ′",
		"text": "Nối hai ô trống thành cặp Mạch Rễ trong 3 lượt."},
	"bell_toll": {"name": "Tiếng Chuông", "cost": 2, "target": "none", "rarity": "ancient", "numeral": "Ⅹ′",
		"text": "Mọi kẻ địch ở hàng giữa bị Choáng."},
}
const SPELL_TARGETS := {"empty": 1, "own_cell": 1, "enemy": 1, "own_unit": 1, "two_own": 2, "mid": 1, "two_empty": 2, "none": 0}

static func is_spell(id: String) -> bool:
	return SPELLS.has(id)

# =============================================================== act 2-3 ritual tiles, bosses, roguelike run

const TILES_MORE := {
	"grave": {"name": "Huyệt Mộ", "short": "Huyệt Mộ", "text": "Sinh vật chết ở đây (không tính hiến tế) để lại 1 Hồn 1/1 Bay cho phe của nó."},
	"darkness": {"name": "Bóng Tối", "short": "Bóng Tối", "text": "Sinh vật đứng đây không bị chọn làm mục tiêu (đòn đi xuyên qua), nhưng cũng không đánh được."},
	"root_link": {"name": "Mạch Rễ", "short": "Mạch Rễ", "text": "Cặp ô coi như kề nhau (hiến tế, di chuyển, Bầy Đàn...). Địch đứng lên một đầu là cắt mạch."},
	"thorns": {"name": "Bụi Gai", "short": "Bụi Gai", "hp": 2, "text": "Sinh vật bước vào (triệu hồi, di chuyển, tiến lên) mất 1 máu."},
	"high_ground": {"name": "Gò Cao", "short": "Gò Cao", "text": "Đứng đây đánh như Bay, nhưng mất Yểm Trợ và nhận thêm 1 sát thương mỗi đòn."},
}

## Bosses: the enemy summoner has a telegraphed skill (shown on your turn, fires on the enemy turn of the same round).
const BOSSES := {
	"candle_keeper": {"name": "Kẻ Giữ Nến", "hp": 18, "every": 3, "skill": "candles",
		"skill_text": "Lửa Nến: mỗi Nến đang cháy gây 1 sát thương lên sinh vật của bạn đứng kề."},
	"plague_bishop": {"name": "Giám Mục Dịch", "hp": 18, "every": 3, "skill": "plague_row",
		"skill_text": "Rao Dịch: mọi sinh vật của bạn ở hàng bị chỉ định bị Trúng Độc."},
	"root_warden": {"name": "Kẻ Gác Rễ", "hp": 22, "every": 3, "skill": "push",
		"skill_text": "Rễ Mọc mỗi 2 lượt. Dưới nửa máu, mỗi 3 lượt: đẩy hàng tiền của bạn lùi 1 hàng (bị chặn thì mất 1 máu)."},
}

const ACTS := [
	{"name": "Nhà Nguyện", "pool": ["bone_thrall", "bone_thrall", "rot_hound", "rot_hound", "mute_nun", "grave_warden"], "elite": "wax_priest",
		"boss": "candle_keeper", "terrain": ["candle", "altar", "holy_ground", "pillar"], "enemy": "Kẻ Hầu Nhà Nguyện"},
	{"name": "Hầm Mộ", "pool": ["bone_thrall", "grave_warden", "zombie", "zombie", "crypt_bat", "mute_nun"], "elite": "maggot_mother",
		"boss": "plague_bishop", "terrain": ["grave", "darkness", "root_link", "thorns"], "enemy": "Kẻ Giữ Mộ"},
	{"name": "Rễ Sâu", "pool": ["zombie", "root_shade", "root_shade", "wood_golem", "crypt_bat", "wood_golem"], "elite": "root_beast",
		"boss": "root_warden", "terrain": ["high_ground", "flood", "root_growth", "candle", "altar", "pillar", "grave", "darkness", "thorns"],
		"enemy": "Kẻ Đào Rễ"},
]

const RUN_HP := 30
## Winning a battle heals a little (balance: HP carried between battles drained too fast). Beating a boss: full heal on the next act.
const WIN_HEAL := 3
## Enemy reserve troops per battle (no troops left + empty board = win).
const ARMY := {"battle": 8, "elite": 8, "boss": 12}
const ENEMY_HP_NORMAL := 14
const ENEMY_HP_ELITE := 15
const COINS := {"battle": [3, 5], "elite": [8, 8], "boss": [15, 15]}
const PRICE := {"common": 5, "rare": 7, "ancient": 8}
const ENGRAVE_PRICE := 6
const REMOVE_PRICE := 5
const CAMP_HEAL := 0.3
const START_DECK := ["rat", "rat", "turtle", "bat", "wolf", "crow", "moth", "light_candle"]
const NODE_NAMES := {"battle": "Trận thường", "elite": "Tinh anh", "camp": "Lửa Trại", "shop": "Chợ Đêm", "event": "Sự Kiện", "boss": "Trùm"}

const EVENTS := {
	"blood_well": {"name": "Giếng Máu", "text": "Một giếng cạn đầy máu đặc. Tiếng thì thầm hứa cho bạn một sinh vật hiếm.",
		"options": [{"id": "drink", "label": "Uống: mất 4 máu, nhận 1 thẻ Hiếm ngẫu nhiên"}, {"id": "leave", "label": "Rời đi"}]},
	"mute_statue": {"name": "Tượng Câm", "text": "Bức tượng không mặt ngậm một đồng xu cổ.",
		"options": [{"id": "coin", "label": "Lấy đồng xu: +8 Đồng Cổ, -2 máu tối đa"}, {"id": "pray", "label": "Cầu nguyện: hồi 5 máu"}]},
	"corpse_stitcher": {"name": "Kẻ Ghép Xác", "text": "Hắn xin một thẻ bất kỳ của bạn, đổi lại thứ gì đó cổ xưa hơn.",
		"options": [{"id": "trade", "label": "Đưa 1 thẻ ngẫu nhiên: nhận 1 thẻ Cổ ngẫu nhiên"}, {"id": "leave", "label": "Rời đi"}]},
}

static func rarity(id: String) -> String:
	if SPELLS.has(id):
		return SPELLS[id]["rarity"]
	if not CREATURES.has(id):
		return ""
	var d: Dictionary = CREATURES[id]
	if d.has("rarity"):
		return d["rarity"]
	if d.get("enemy", false) or d.get("token", false) or id == "acolyte":
		return ""
	return "rare" if id == "spider" else "common"

## Every card the player can get, by rarity.
static func pool_of(r: String) -> Array:
	var out: Array = []
	for id in CREATURES:
		if rarity(id) == r:
			out.append(id)
	for id in SPELLS:
		if SPELLS[id]["rarity"] == r:
			out.append(id)
	return out

## Cost and stats of a deck card (includes pacts, Campfire upgrades, lives lost to Nine Lives).
static func card_stats(card: Dictionary) -> Dictionary:
	var id: String = card["id"]
	if SPELLS.has(id):
		var s: Dictionary = SPELLS[id]
		return {"cost": int(s["cost"]), "hp_cost": int(s.get("hp_cost", 0)), "atk": 0, "hp": 0}
	var d: Dictionary = CREATURES[id]
	var blood := 0
	var flesh := 0
	for p in card.get("pacts", []):
		if p["kind"] == "blood":
			blood += 1
		elif p["kind"] == "flesh":
			flesh += 1
	var base: int = int(card.get("base_cost", d["cost"]))
	var cost := base + blood
	if blood > 0:
		cost = mini(cost, MAX_COST)
	var buff: Array = card.get("buff", [0, 0])
	return {"cost": cost, "hp_cost": int(d.get("hp_cost", 0)),
		"atk": maxi(0, int(d["atk"]) - flesh + int(buff[0])),
		"hp": maxi(1, int(d["hp"]) - flesh + int(buff[1]) - int(card.get("hp_loss", 0)))}

static func hp_cost(id: String) -> int:
	if SPELLS.has(id):
		return int(SPELLS[id].get("hp_cost", 0))
	return int(CREATURES[id].get("hp_cost", 0)) if CREATURES.has(id) else 0

static func tile_def(id: String) -> Dictionary:
	if TILES.has(id):
		return TILES[id]
	return TILES_MORE.get(id, {"name": id, "short": id, "text": ""})

## Starting HP of a tile kind (0 = ground effect without HP).
static func tile_max_hp(id: String) -> int:
	return int(tile_def(id).get("hp", 0))

## Physical tiles have HP, block attacks as soft walls and can be destroyed.
static func tile_has_hp(id: String) -> bool:
	return tile_def(id).has("hp")

static func creature(id: String) -> Dictionary:
	return CREATURES[id]

static func cname(id: String) -> String:
	if SPELLS.has(id):
		return SPELLS[id]["name"]
	return CREATURES[id]["name"] if CREATURES.has(id) else id

static func tname(id: String) -> String:
	if TRAITS.has(id):
		return TRAITS[id]["name"]
	if STATUS.has(id):
		return STATUS[id]["name"]
	return id

## Asset files (card art, models, icons) and old save data still use the original Vietnamese IDs.
## Maps the English ID used in code to that legacy file/save name.
const LEGACY_IDS := {"acolyte": "tin_do", "bat": "doi", "wolf": "soi", "turtle": "rua", "rat": "chuot", "rat_pup": "chuot_con",
	"spider": "nhen", "crow": "qua", "crow_spirit": "hon_qua", "viper": "ran", "plague_wolf": "soi_dich", "bone_thrall": "xuong",
	"rot_hound": "cho_muc", "grave_warden": "gac_mo", "mute_nun": "nu_tu", "ant": "kien", "moth": "thieu_than", "root_worm": "giun_re",
	"toad": "coc", "goat": "de_te", "black_cat": "meo_den", "root_stag": "nai_re", "owl": "cu_meo", "cave_bear": "gau_hang",
	"flying_head": "ma_lai", "river_serpent": "thuong_luong", "shadow_wolf": "soi_bong", "spider_queen": "nhen_chua",
	"nest_turtle": "rua_to", "funeral_crow": "qua_tang", "rat_king": "chuot_chua", "spiderling": "nhen_con", "zombie": "than_ma",
	"crypt_bat": "doi_mo", "root_shade": "bong_re", "wood_golem": "nguoi_go", "wax_priest": "thay_te_sap",
	"maggot_mother": "me_gioi", "root_beast": "thu_re", "maggot": "gioi",
	"lifesteal": "hut_mau", "venom": "noc_doc", "blood_venom": "huyet_doc", "predator": "san_moi", "hard_shell": "mai_cung",
	"breed": "sinh_soi", "stun_web": "to_choang", "haunt": "vong_hon", "contagion": "lay_dich", "swarm": "bay_dan",
	"guardian": "che_chan", "devoted": "hien_than", "nine_lives": "chin_mang", "toxic_skin": "da_doc", "burrow": "dao_hang",
	"take_root": "ben_re", "root_antlers": "gac_re", "devour": "hap_thu", "corpse_burst": "no_xac", "venom_web": "to_doc",
	"stone_nest": "to_da", "hungry_ghost": "hon_doi", "ambush": "rinh_rap", "brood_swarm": "mau_bay", "fire_soul": "hon_lua",
	"spider_nest": "o_nhen", "shell_regrowth": "mai_hoi", "funeral": "tang_le", "kindle": "thap_sang", "brood": "ap_trung",
	"poisoned": "trung_doc", "stunned": "choang",
	"light_candle": "thap_nen", "blood_offering": "mau_hien", "minor_curse": "loi_nguyen", "body_swap": "thay_xac",
	"salt_ground": "rai_muoi", "dig_grave": "dao_huyet", "raise_pillar": "dung_cot", "fleeting_mark": "khac_tam",
	"link_roots": "noi_mach", "bell_toll": "tieng_chuong"}

static func asset_id(id: String) -> String:
	if id.ends_with("_huyetdoc"):
		return asset_id(id.trim_suffix("_huyetdoc")) + "_huyetdoc"
	return LEGACY_IDS.get(id, id)

## Inverse of LEGACY_IDS: old save data ID -> English ID.
static func from_legacy(id: String) -> String:
	for k in LEGACY_IDS:
		if LEGACY_IDS[k] == id:
			return k
	return id
