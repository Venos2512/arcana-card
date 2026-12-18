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
	# ---- Giai đoạn 1 (docs/DESIGN.md mục 7). rarity: T thường, H hiếm, C cổ. hp_cost: Huyết Giá (trả máu Triệu Hồi Sư).
	"kien": {"name": "Kiến", "atk": 1, "hp": 1, "cost": 0, "innate": ["bay_dan"], "marked": false, "numeral": "XVIII",
		"part": "hàm kìm", "rarity": "T", "flavor": "Một con thì nhỏ. Cả tổ thì không."},
	"thieu_than": {"name": "Thiêu Thân", "atk": 1, "hp": 1, "cost": 0, "innate": ["thieu_than"], "marked": false, "numeral": "XIX",
		"part": "đôi cánh bụi", "rarity": "T", "flavor": "Nó biết ngọn lửa sẽ giết nó. Nó vẫn bay tới."},
	"giun_re": {"name": "Giun Rễ", "atk": 0, "hp": 2, "cost": 0, "innate": ["dao_hang"], "marked": false, "numeral": "XX",
		"part": "đốt thân", "rarity": "T", "flavor": "Đất mềm dưới bàn tế là nhà của nó."},
	"coc": {"name": "Cóc", "atk": 1, "hp": 3, "cost": 1, "innate": ["da_doc"], "marked": false, "numeral": "XXI",
		"part": "lớp da sần", "rarity": "T", "flavor": "Cắn nó một lần, nhớ nó cả đời."},
	"de_te": {"name": "Dê Tế", "atk": 0, "hp": 2, "cost": 0, "innate": ["hien_than"], "marked": false, "numeral": "XXII",
		"part": "cặp sừng", "rarity": "H", "flavor": "Sinh ra để nằm trên bàn thờ."},
	"meo_den": {"name": "Mèo Đen", "atk": 2, "hp": 3, "cost": 1, "innate": ["chin_mang"], "marked": false, "numeral": "XXIII",
		"part": "đôi mắt", "rarity": "H", "flavor": "Chết chín lần vẫn chưa đủ."},
	"nai_re": {"name": "Nai Rễ", "atk": 2, "hp": 4, "cost": 2, "innate": ["gac_re", "ben_re"], "marked": false, "numeral": "XXIV",
		"part": "gạc rễ", "rarity": "H", "flavor": "Đứng yên đủ lâu, rễ mọc ra từ móng."},
	"cu_meo": {"name": "Cú Mèo", "atk": 2, "hp": 2, "cost": 0, "hp_cost": 4, "innate": ["hap_thu"], "marked": false, "numeral": "XXV",
		"part": "cặp mắt tròn", "rarity": "H", "flavor": "Nó nuốt cả tiếng kêu cuối cùng."},
	"gau_hang": {"name": "Gấu Hang", "atk": 4, "hp": 6, "cost": 3, "innate": ["che_chan"], "marked": false, "numeral": "XXVI",
		"part": "tấm lưng", "rarity": "C", "flavor": "Hang này là của nó trước khi có người."},
	"ma_lai": {"name": "Ma Lai", "atk": 3, "hp": 3, "cost": 0, "hp_cost": 6, "innate": ["hut_mau", "no_xac"], "marked": false, "numeral": "XXVII",
		"part": "cái đầu lìa", "rarity": "C", "flavor": "Đêm xuống, đầu nó rời thân đi tìm máu."},
	"thuong_luong": {"name": "Thuồng Luồng", "atk": 4, "hp": 6, "cost": 3, "innate": ["mai_cung"], "marked": false, "numeral": "XXVIII",
		"part": "vảy lưng", "rarity": "C", "flavor": "Nước ngầm dưới hang chảy theo nhịp thở của nó."},
	# ---- Giai đoạn 2: dạng tiến hoá (cost = giá của loài gốc khi thẻ đã tiến hoá nằm trong bộ bài)
	"soi_bong": {"name": "Sói Bóng", "atk": 4, "hp": 3, "cost": 1, "innate": ["san_moi"], "marked": false, "numeral": "XXIX",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Chỉ còn lại ánh mắt và cái bóng."},
	"nhen_chua": {"name": "Nhện Chúa", "atk": 3, "hp": 5, "cost": 2, "innate": ["to_choang", "o_nhen"], "marked": false, "numeral": "XXX",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Cả hang đá là mạng của nó."},
	"rua_to": {"name": "Rùa Tổ", "atk": 1, "hp": 5, "cost": 0, "innate": ["mai_cung", "mai_hoi"], "marked": false, "numeral": "XXXI",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Trên mai nó, cả một đàn chuột sinh sống."},
	"qua_tang": {"name": "Quạ Tang", "atk": 2, "hp": 3, "cost": 1, "innate": ["vong_hon", "tang_le"], "marked": false, "numeral": "XXXII",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Nó đến dự mọi đám tang, kể cả của chính nó."},
	"chuot_chua": {"name": "Chuột Chúa", "atk": 2, "hp": 3, "cost": 0, "innate": ["sinh_soi", "chuot_chua"], "marked": false, "numeral": "XXXIII",
		"part": "toàn thân", "token": true, "evolved": true, "flavor": "Vương miện của nó làm bằng đuôi của con cháu."},
	"nhen_con": {"name": "Nhện Con", "atk": 1, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "·",
		"part": "thân mình", "token": true, "flavor": "Trăm con, một ý."},
	# ---- Giai đoạn 4: kẻ địch chặng 2-3 và tinh anh
	"than_ma": {"name": "Thây Ma", "atk": 2, "hp": 3, "cost": 0, "innate": [], "marked": false, "numeral": "XXXIV",
		"part": "lồng ngực", "enemy": true, "flavor": "Đã chết, nhưng chưa ai báo cho nó."},
	"doi_mo": {"name": "Dơi Mộ", "atk": 1, "hp": 2, "cost": 0, "innate": [], "marked": false, "numeral": "XXXV",
		"part": "đôi cánh rách", "enemy": true, "flavor": "Treo ngược trên vòm hầm mộ hàng trăm năm."},
	"bong_re": {"name": "Bóng Rễ", "atk": 2, "hp": 2, "cost": 0, "innate": [], "marked": false, "numeral": "XXXVI",
		"part": "mũi rễ", "enemy": true, "flavor": "Rễ cây biết đâm."},
	"nguoi_go": {"name": "Người Gỗ", "atk": 2, "hp": 4, "cost": 0, "innate": [], "marked": false, "numeral": "XXXVII",
		"part": "thân gỗ", "enemy": true, "flavor": "Đẽo từ thân cây đã nuốt một người."},
	"thay_te_sap": {"name": "Thầy Tế Sáp", "atk": 2, "hp": 5, "cost": 0, "innate": ["thap_sang"], "marked": false, "numeral": "XXXVIII",
		"part": "bàn tay sáp", "enemy": true, "elite": true, "flavor": "Sáp chảy từ tay hắn không bao giờ nguội."},
	"me_gioi": {"name": "Mẹ Giòi", "atk": 1, "hp": 5, "cost": 0, "innate": ["ap_trung"], "marked": false, "numeral": "XXXIX",
		"part": "cái bụng", "enemy": true, "elite": true, "flavor": "Nó không đánh. Nó đẻ."},
	"thu_re": {"name": "Thú Rễ", "atk": 3, "hp": 6, "cost": 0, "innate": ["che_chan"], "marked": false, "numeral": "XL",
		"part": "bộ giáp rễ", "enemy": true, "elite": true, "flavor": "Rễ cây mọc thành hình một con thú để bảo vệ cây."},
	"gioi": {"name": "Giòi", "atk": 1, "hp": 1, "cost": 0, "innate": [], "marked": false, "numeral": "·",
		"part": "thân mềm", "enemy": true, "token": true, "flavor": "Đói."},
}

## Sinh vật mới của giai đoạn 1 (dùng cho prototype: bộ bài thử và phần thưởng).
const NEW_CREATURES := ["kien", "thieu_than", "giun_re", "coc", "de_te", "meo_den", "nai_re", "cu_meo",
	"gau_hang", "ma_lai", "thuong_luong"]

## Ô nghi lễ (địa hình). Chặng 1: Nến, Bàn Thờ, Đất Thánh, Cột Đá.
const TILES := {
	"nen": {"name": "Nến", "short": "Nến", "text": "Sinh vật đứng kề (trên/dưới/trái/phải) được +1 công, cả hai phe. Sinh vật bước lên ô này làm nến tắt."},
	"ban_tho": {"name": "Bàn Thờ", "short": "Bàn Thờ", "text": "Vật hiến tế đứng trên ô này cho 2 máu thay vì 1."},
	"dat_thanh": {"name": "Đất Thánh", "short": "Đất Thánh", "text": "Kẻ địch không bước vào được ô này."},
	"cot_da": {"name": "Cột Đá", "short": "Cột Đá", "text": "Không ai đứng được. Chặn mọi đòn đánh đi qua, kể cả Bay."},
}
const TERRAIN_SETS := {0: ["nen", "ban_tho", "dat_thanh", "cot_da"],
	1: ["huyet_mo", "bong_toi", "mach_re", "bui_gai"],
	2: ["go_cao", "nuoc_dang", "re_moc", "nen", "ban_tho", "cot_da", "huyet_mo", "bong_toi", "bui_gai"]}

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
	"bay_dan": {"name": "Bầy Đàn", "text": "+1 công cho mỗi đồng minh đứng kề cũng có Bầy Đàn."},
	"che_chan": {"name": "Che Chắn", "text": "Đòn đánh nhắm vào đồng minh ở ô kề trái/phải chuyển sang nó."},
	"hien_than": {"name": "Hiến Thân", "text": "Khi bị hiến tế: cho 2 máu thay vì 1."},
	"chin_mang": {"name": "Chín Mạng", "text": "Khi chết hoặc bị hiến tế: thẻ trở về tay, máu tối đa -1 đến hết trận. Máu tối đa về 0 thì mất hẳn."},
	"da_doc": {"name": "Da Độc", "text": "Kẻ đánh trúng nó bị Trúng Độc."},
	"thieu_than": {"name": "Thiêu Thân", "text": "Đứng kề Nến được +2 công (thay vì +1)."},
	"dao_hang": {"name": "Đào Hang", "text": "Mỗi lượt di chuyển 1 lần miễn phí (không tính lượt di chuyển), tới ô kề hoặc ô trống bất kỳ cùng làn."},
	"ben_re": {"name": "Bén Rễ", "text": "Đầu lượt, nếu lượt trước không di chuyển: +1 máu tối đa (tối đa +3 mỗi trận)."},
	"gac_re": {"name": "Gạc Rễ", "text": "Yểm Trợ của nó cho đồng minh đứng ngay phía trước là +2."},
	"hap_thu": {"name": "Hấp Thụ", "text": "Khi đồng minh đứng kề bị hiến tế: +1 công đến hết trận."},
	"no_xac": {"name": "Nổ Xác", "text": "Khi chết (không tính hiến tế): gây 1 sát thương lên mọi kẻ địch đứng kề."},
	# ---- đột biến mới (giai đoạn 2)
	"to_doc": {"name": "Tơ Độc", "text": "Có Tơ Choáng; tơ gây thêm Trúng Độc và giăng lại sau mỗi 3 lượt.", "mutation": true},
	"to_da": {"name": "Tổ Đá", "text": "Có Mai Cứng. Mỗi lần Mai Cứng chặn đòn: sinh Chuột Con ở ô kề trống.", "mutation": true},
	"hon_doi": {"name": "Hồn Đói", "text": "Có Vong Hồn. Hồn sinh ra mang Hút Máu.", "mutation": true},
	"rinh_rap": {"name": "Rình Rập", "text": "+2 công khi đánh kẻ địch đang Choáng hoặc Trúng Độc.", "mutation": true},
	"mau_bay": {"name": "Mẫu Bầy", "text": "Có Sinh Sôi. Chuột Con sinh ra mang Bầy Đàn.", "mutation": true},
	"hon_lua": {"name": "Hồn Lửa", "text": "Khi chết hoặc bị hiến tế: để lại Nến đang cháy ở ô của nó.", "mutation": true},
	# ---- đặc tính chỉ có qua tiến hoá
	"o_nhen": {"name": "Ổ Nhện", "text": "Khi vào bàn: sinh 2 Nhện Con 1/1 ở ô trống gần nhất.", "evo_only": true},
	"mai_hoi": {"name": "Mai Tái Sinh", "text": "Mai Cứng hồi lại đầu mỗi lượt của bạn.", "evo_only": true},
	"tang_le": {"name": "Tang Lễ", "text": "Vong Hồn sinh 3 Hồn thay vì 2.", "evo_only": true},
	"chuot_chua": {"name": "Chúa Đàn", "text": "Đầu lượt của bạn: sinh Chuột Con ở ô trống gần nhất.", "evo_only": true},
	# ---- đặc tính tinh anh
	"thap_sang": {"name": "Thắp Sáng", "text": "Đầu lượt địch: thắp Nến ở một ô trống kề nó.", "evo_only": true},
	"ap_trung": {"name": "Ấp Trứng", "text": "Đầu lượt địch (lượt chẵn): sinh Giòi 1/1 ở ô ngay sau nó nếu trống, tối đa 3 con.", "evo_only": true},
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

# =============================================================== Giai đoạn 2: đột biến, khế ước, tiến hoá

## Đột biến: cặp đặc tính -> đột biến. rite = điều kiện Giá Nghi Lễ (cố định theo đột biến).
const MUTATIONS := {
	"huyet_doc": {"pair": ["hut_mau", "noc_doc"], "part": "nanh", "hint": MUTATION_HINT,
		"rite": "poisoned", "rite_text": "Một vật hiến tế đang Trúng Độc."},
	"to_doc": {"pair": ["to_choang", "noc_doc"], "part": "tơ", "hint": "Sợi tơ thấm nọc. Kẻ sa lưới sẽ không tỉnh lại nguyên vẹn.",
		"rite": "same_row", "rite_text": "Các vật hiến tế đứng cùng một hàng."},
	"to_da": {"pair": ["mai_cung", "sinh_soi"], "part": "mai", "hint": "Một cái mai đủ rộng để làm tổ.",
		"rite": "rat", "rite_text": "Một vật hiến tế là Chuột hoặc Chuột Con."},
	"hon_doi": {"pair": ["vong_hon", "hut_mau"], "part": "lông", "hint": "Linh hồn cũng biết khát.",
		"rite": "ghost", "rite_text": "Một vật hiến tế là Hồn."},
	"rinh_rap": {"pair": ["san_moi", "to_choang"], "part": "mắt", "hint": "Thợ săn kiên nhẫn nhất là kẻ chờ con mồi sa lưới.",
		"rite": "alone", "rite_text": "Triệu hồi vào ô không có đồng minh đứng kề."},
	"mau_bay": {"pair": ["bay_dan", "sinh_soi"], "part": "bụng", "hint": "Đàn con sinh ra đã biết đứng cạnh nhau.",
		"rite": "pack", "rite_text": "Một vật hiến tế có Bầy Đàn."},
	"hon_lua": {"pair": ["thieu_than", "vong_hon"], "part": "tro", "hint": "Linh hồn lao vào lửa, và trở thành lửa.",
		"rite": "candle", "rite_text": "Triệu hồi vào ô kề Nến đang cháy."},
}

## Khế ước khi nhận đột biến hoặc tiến hoá.
const PACTS := {
	"mau": {"name": "Giá Máu", "text": "+1 máu hiến tế khi triệu hồi (từ lần sau). Chỉ số giữ nguyên."},
	"xac": {"name": "Giá Xác", "text": "-1 công và -1 máu ngay lập tức (tối thiểu 0 công / 1 máu). Giá giữ nguyên."},
	"nghi_le": {"name": "Giá Nghi Lễ", "text": "Giữ nguyên giá và chỉ số, nhưng khi triệu hồi phải đúng điều kiện; thiếu thì trả thêm 2 máu hiến tế."},
}
const MAX_COST := 4

## Tiến hoá (sân lưới): loài gốc + đột biến -> dạng mới khi đạt mốc.
## trigger: poison (độc của nó gây sát thương) | kills | stuns | blocks | hits | turns
const EVO := [
	{"from": "soi", "needs": "huyet_doc", "to": "soi_dich", "trigger": "poison", "count": 1},
	{"from": "soi", "needs": "rinh_rap", "to": "soi_bong", "trigger": "kills", "count": 2},
	{"from": "nhen", "needs": "to_doc", "to": "nhen_chua", "trigger": "stuns", "count": 2},
	{"from": "rua", "needs": "to_da", "to": "rua_to", "trigger": "blocks", "count": 1},
	{"from": "qua", "needs": "hon_doi", "to": "qua_tang", "trigger": "hits", "count": 3},
	{"from": "chuot", "needs": "mau_bay", "to": "chuot_chua", "trigger": "turns", "count": 3},
]
const EVO_TRIGGER_TEXT := {"poison": "độc của nó gây sát thương %d lần", "kills": "hạ %d kẻ địch", "stuns": "làm choáng %d kẻ địch",
	"blocks": "Mai Cứng chặn %d đòn", "hits": "đánh trúng %d lần", "turns": "sống qua %d lượt"}

static func evo_for(id: String, slots: Array) -> Dictionary:
	for e in EVO:
		if e["from"] == id and e["needs"] in slots:
			return e
	return {}

# =============================================================== Giai đoạn 4: thẻ phép

## target: empty (ô trống hàng 1-4) | own_cell (ô trống của bạn không có Vết Máu) | enemy | own_unit
##         | two_own (2 sinh vật của bạn) | mid (ô hàng giữa không có địch) | two_empty | none
const SPELLS := {
	"thap_nen": {"name": "Thắp Nến", "cost": 0, "target": "empty", "rarity": "T", "numeral": "Ⅰ′",
		"text": "Đặt Nến đang cháy lên một ô trống (vĩnh viễn)."},
	"mau_hien": {"name": "Máu Hiến", "cost": 0, "hp_cost": 2, "target": "own_cell", "rarity": "T", "numeral": "Ⅱ′",
		"text": "Triệu Hồi Sư mất 2 máu, đặt Vết Máu lên một ô của bạn."},
	"loi_nguyen": {"name": "Lời Nguyền Ngắn", "cost": 1, "target": "enemy", "rarity": "T", "numeral": "Ⅲ′",
		"text": "Một kẻ địch bị Trúng Độc."},
	"thay_xac": {"name": "Thay Xác", "cost": 1, "target": "two_own", "rarity": "T", "numeral": "Ⅳ′",
		"text": "Đổi chỗ hai sinh vật của bạn (không tính lượt di chuyển)."},
	"rai_muoi": {"name": "Rải Muối", "cost": 1, "target": "mid", "rarity": "H", "numeral": "Ⅴ′",
		"text": "Biến một ô hàng giữa thành Đất Thánh trong 3 lượt."},
	"dao_huyet": {"name": "Đào Huyệt", "cost": 1, "target": "empty", "rarity": "H", "numeral": "Ⅵ′",
		"text": "Đặt Huyệt Mộ lên một ô trống trong 3 lượt."},
	"dung_cot": {"name": "Dựng Cột", "cost": 1, "target": "empty", "rarity": "H", "numeral": "Ⅶ′",
		"text": "Dựng Cột Đá lên một ô trống trong 2 lượt."},
	"khac_tam": {"name": "Khắc Tạm", "cost": 1, "target": "own_unit", "rarity": "H", "numeral": "Ⅷ′",
		"text": "Một sinh vật của bạn có Dấu đến hết lượt (truyền được đặc tính khi bị hiến)."},
	"noi_mach": {"name": "Nối Mạch", "cost": 2, "target": "two_empty", "rarity": "C", "numeral": "Ⅸ′",
		"text": "Nối hai ô trống thành cặp Mạch Rễ trong 3 lượt."},
	"tieng_chuong": {"name": "Tiếng Chuông", "cost": 2, "target": "none", "rarity": "C", "numeral": "Ⅹ′",
		"text": "Mọi kẻ địch ở hàng giữa bị Choáng."},
}
const SPELL_TARGETS := {"empty": 1, "own_cell": 1, "enemy": 1, "own_unit": 1, "two_own": 2, "mid": 1, "two_empty": 2, "none": 0}

static func is_spell(id: String) -> bool:
	return SPELLS.has(id)

# =============================================================== ô nghi lễ chặng 2-3, trùm, vòng roguelike

const TILES_MORE := {
	"huyet_mo": {"name": "Huyệt Mộ", "short": "Huyệt Mộ", "text": "Sinh vật chết ở đây (không tính hiến tế) để lại 1 Hồn 1/1 Bay cho phe của nó."},
	"bong_toi": {"name": "Bóng Tối", "short": "Bóng Tối", "text": "Sinh vật đứng đây không bị chọn làm mục tiêu (đòn đi xuyên qua), nhưng cũng không đánh được."},
	"mach_re": {"name": "Mạch Rễ", "short": "Mạch Rễ", "text": "Cặp ô coi như kề nhau (hiến tế, di chuyển, Bầy Đàn...). Địch đứng lên một đầu là cắt mạch."},
	"bui_gai": {"name": "Bụi Gai", "short": "Bụi Gai", "text": "Sinh vật bước vào (triệu hồi, di chuyển, tiến lên) mất 1 máu."},
	"go_cao": {"name": "Gò Cao", "short": "Gò Cao", "text": "Đứng đây đánh như Bay, nhưng mất Yểm Trợ và nhận thêm 1 sát thương mỗi đòn."},
}

## Trùm: Triệu Hồi Sư địch có kỹ năng báo trước (hiện ở lượt bạn, kích hoạt ở lượt địch cùng vòng).
const BOSSES := {
	"ke_giu_nen": {"name": "Kẻ Giữ Nến", "hp": 18, "every": 3, "skill": "candles",
		"skill_text": "Lửa Nến: mỗi Nến đang cháy gây 1 sát thương lên sinh vật của bạn đứng kề."},
	"giam_muc_dich": {"name": "Giám Mục Dịch", "hp": 18, "every": 3, "skill": "plague_row",
		"skill_text": "Rao Dịch: mọi sinh vật của bạn ở hàng bị chỉ định bị Trúng Độc."},
	"ke_gac_re": {"name": "Kẻ Gác Rễ", "hp": 22, "every": 3, "skill": "push",
		"skill_text": "Rễ Mọc mỗi 2 lượt. Dưới nửa máu, mỗi 3 lượt: đẩy hàng tiền của bạn lùi 1 hàng (bị chặn thì mất 1 máu)."},
}

const ACTS := [
	{"name": "Nhà Nguyện", "pool": ["xuong", "xuong", "cho_muc", "cho_muc", "nu_tu", "gac_mo"], "elite": "thay_te_sap",
		"boss": "ke_giu_nen", "terrain": ["nen", "ban_tho", "dat_thanh", "cot_da"], "enemy": "Kẻ Hầu Nhà Nguyện"},
	{"name": "Hầm Mộ", "pool": ["xuong", "gac_mo", "than_ma", "than_ma", "doi_mo", "nu_tu"], "elite": "me_gioi",
		"boss": "giam_muc_dich", "terrain": ["huyet_mo", "bong_toi", "mach_re", "bui_gai"], "enemy": "Kẻ Giữ Mộ"},
	{"name": "Rễ Sâu", "pool": ["than_ma", "bong_re", "bong_re", "nguoi_go", "doi_mo", "nguoi_go"], "elite": "thu_re",
		"boss": "ke_gac_re", "terrain": ["go_cao", "nuoc_dang", "re_moc", "nen", "ban_tho", "cot_da", "huyet_mo", "bong_toi", "bui_gai"],
		"enemy": "Kẻ Đào Rễ"},
]

const RUN_HP := 30
## Thắng trận hồi một ít máu (cân bằng: máu giữ qua trận hao quá nhanh). Hạ trùm: hồi đầy khi sang chặng.
const WIN_HEAL := 3
## Quân dự bị của địch mỗi trận (hết quân + sạch bàn = thắng).
const ARMY := {"battle": 8, "elite": 8, "boss": 12}
const ENEMY_HP_NORMAL := 14
const ENEMY_HP_ELITE := 15
const COINS := {"battle": [3, 5], "elite": [8, 8], "boss": [15, 15]}
const PRICE := {"T": 5, "H": 7, "C": 8}
const ENGRAVE_PRICE := 6
const REMOVE_PRICE := 5
const CAMP_HEAL := 0.3
const START_DECK := ["chuot", "chuot", "rua", "doi", "soi", "qua", "thieu_than", "thap_nen"]
const NODE_NAMES := {"battle": "Trận thường", "elite": "Tinh anh", "camp": "Lửa Trại", "shop": "Chợ Đêm", "event": "Sự Kiện", "boss": "Trùm"}

const EVENTS := {
	"gieng_mau": {"name": "Giếng Máu", "text": "Một giếng cạn đầy máu đặc. Tiếng thì thầm hứa cho bạn một sinh vật hiếm.",
		"options": [{"id": "drink", "label": "Uống: mất 4 máu, nhận 1 thẻ Hiếm ngẫu nhiên"}, {"id": "leave", "label": "Rời đi"}]},
	"tuong_cam": {"name": "Tượng Câm", "text": "Bức tượng không mặt ngậm một đồng xu cổ.",
		"options": [{"id": "coin", "label": "Lấy đồng xu: +8 Đồng Cổ, -2 máu tối đa"}, {"id": "pray", "label": "Cầu nguyện: hồi 5 máu"}]},
	"ke_ghep_xac": {"name": "Kẻ Ghép Xác", "text": "Hắn xin một thẻ bất kỳ của bạn, đổi lại thứ gì đó cổ xưa hơn.",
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
	if d.get("enemy", false) or d.get("token", false) or id == "tin_do":
		return ""
	return "H" if id == "nhen" else "T"

## Mọi thẻ người chơi có thể nhận theo độ hiếm.
static func pool_of(r: String) -> Array:
	var out: Array = []
	for id in CREATURES:
		if rarity(id) == r:
			out.append(id)
	for id in SPELLS:
		if SPELLS[id]["rarity"] == r:
			out.append(id)
	return out

## Giá, chỉ số của một thẻ trong bộ bài (tính khế ước, nâng cấp Lửa Trại, mất mạng Chín Mạng).
static func card_stats(card: Dictionary) -> Dictionary:
	var id: String = card["id"]
	if SPELLS.has(id):
		var s: Dictionary = SPELLS[id]
		return {"cost": int(s["cost"]), "hp_cost": int(s.get("hp_cost", 0)), "atk": 0, "hp": 0}
	var d: Dictionary = CREATURES[id]
	var mau := 0
	var xac := 0
	for p in card.get("pacts", []):
		if p["kind"] == "mau":
			mau += 1
		elif p["kind"] == "xac":
			xac += 1
	var base: int = int(card.get("base_cost", d["cost"]))
	var cost := base + mau
	if mau > 0:
		cost = mini(cost, MAX_COST)
	var buff: Array = card.get("buff", [0, 0])
	return {"cost": cost, "hp_cost": int(d.get("hp_cost", 0)),
		"atk": maxi(0, int(d["atk"]) - xac + int(buff[0])),
		"hp": maxi(1, int(d["hp"]) - xac + int(buff[1]) - int(card.get("hp_loss", 0)))}

static func hp_cost(id: String) -> int:
	if SPELLS.has(id):
		return int(SPELLS[id].get("hp_cost", 0))
	return int(CREATURES[id].get("hp_cost", 0)) if CREATURES.has(id) else 0

static func tile_def(id: String) -> Dictionary:
	if TILES.has(id):
		return TILES[id]
	return TILES_MORE.get(id, {"name": id, "short": id, "text": ""})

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
