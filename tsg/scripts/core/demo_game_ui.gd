extends Control
## 完整可玩 Demo 壳子（开局4次3选1 -> 16节点多路地图 -> 商店买包/卖卡/装备/专属定制 -> 多爪牙战斗与三阶段Boss）
## 使用方法：
## 1. 确保 scripts/core/ 里已有：dice_data.gd、card_data.gd、enemy_intent_data.gd、emotion_manager.gd、deck_manager.gd、clash_resolver.gd、run_state.gd
## 2. 新建一个 User Interface (Control) 场景，挂载本脚本并保存
## 3. 按 F6 运行即可完整跑通一局 Demo！

var run := RunState.new()
var current_screen: String = "draft"  ## draft | map | shop | deck_editor | battle | event | victory | gameover

# 开局选卡状态
var starter_minion_id: String = "minion_ironwall"
var draft_step: int = 0  ## 0..4（0=选爪牙，1..4=4次3选1）

# 卡组编辑器状态
var editor_return_screen: String = "map"  ## map | shop
var editor_filter: String = "all"  ## all | minion_ironwall | minion_counter | minion_support | neutral

# 当前正在进行的节点
var active_node: Dictionary = {}

# ================= 战斗内临时状态 =================
var battle_deck := DeckManager.new()
var battle_minions: Array = []  ## 同场出战的多名已激活爪牙
var player_block: int = 0
var enemy_name: String = ""
var enemy_hp: int = 30
var enemy_max_hp: int = 30
var enemy_block: int = 0
var enemy_strength: int = 0
var enemy_phase: int = 1
var is_boss_battle: bool = false
var is_elite_battle: bool = false
var enemy_slots: Array[CardData] = []
var enemy_slot_pointer: int = 0
var enemy_intent: EnemyIntentData = null
var battle_logs: Array[String] = []
var battle_finished: bool = false

# UI 根容器
var stage_bg: ColorRect
var main_container: VBoxContainer


func _ready() -> void:
	_setup_window_and_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	stage_bg = ColorRect.new()
	stage_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage_bg.color = Color(0.11, 0.13, 0.18)
	add_child(stage_bg)

	main_container = VBoxContainer.new()
	main_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_container.offset_left = 24
	main_container.offset_right = -24
	main_container.offset_top = 18
	main_container.offset_bottom = -18
	main_container.add_theme_constant_override("separation", 12)
	add_child(main_container)

	_show_starter_draft()


func _setup_window_and_theme() -> void:
	var win := get_window()
	if win != null:
		var screen_rect := DisplayServer.screen_get_usable_rect()
		var w := mini(1600, int(screen_rect.size.x * 0.90))
		var h := mini(960, int(screen_rect.size.y * 0.90))
		win.size = Vector2i(w, h)
		win.position = screen_rect.position + (screen_rect.size - win.size) / 2
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND

	var ui_theme := Theme.new()
	ui_theme.default_font_size = 20
	theme = ui_theme


func _clear_main() -> void:
	for c in main_container.get_children():
		main_container.remove_child(c)
		c.queue_free()


func _add_top_bar(title_text: String) -> void:
	var bar := HBoxContainer.new()
	main_container.add_child(bar)

	var lbl_title := Label.new()
	lbl_title.text = title_text
	lbl_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_title.add_theme_font_size_override("font_size", 26)
	bar.add_child(lbl_title)

	var active_ids := run.get_active_minion_ids()
	var lbl_stat := Label.new()
	lbl_stat.text = "牌手HP: %d/%d  |  金币: %d  |  出战爪牙: %d名  |  出战卡组: %d张  |  背包: %d张  |  遗物: %d" % [
		run.player_hp, run.player_max_hp, run.gold, active_ids.size(), run.master_deck.size(), run.card_inventory.size(), run.relics.size()
	]
	bar.add_child(lbl_stat)


# ==============================================================================
# 界面 1：开局选爪牙 + 4 次 3 选 1 初始卡组
# ==============================================================================
func _show_starter_draft() -> void:
	current_screen = "draft"
	stage_bg.color = Color(0.11, 0.13, 0.18)
	_clear_main()
	_add_top_bar("开局构筑：选择初始爪牙与 4 次 3 选 1 卡牌（%d / 4）" % [draft_step])

	if draft_step == 0 and run.master_deck.is_empty():
		var tip := Label.new()
		tip.text = "请选择你的首发爪牙（后续可在商店买扩展包凑齐 ≥4 张牌激活其他爪牙）："
		main_container.add_child(tip)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		main_container.add_child(row)
		for mid in run.minions.keys():
			var m: Dictionary = run.minions[mid]
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(360, 120)
			btn.text = "%s\nHP:%d | 力量:%d\n%s" % [m["name"], m["max_hp"], m["base_strength"], m["role"]]
			btn.pressed.connect(func():
				starter_minion_id = mid
				draft_step = 1
				call_deferred("_show_starter_draft")
			)
			row.add_child(btn)

		var btn_quick := Button.new()
		btn_quick.custom_minimum_size = Vector2(420, 56)
		btn_quick.text = "⚡ 一键默认开局（铁壁卫士 + 4张初始卡，直接进入 16 节点地图）"
		btn_quick.pressed.connect(func():
			btn_quick.disabled = true
			starter_minion_id = "minion_ironwall"
			run.master_deck.clear()
			for idx in range(4):
				run.master_deck.append(RunState.create_card_from_pool(starter_minion_id, idx))
			draft_step = 5
			call_deferred("_show_map")
		)
		main_container.add_child(btn_quick)
		return

	if draft_step >= 1 and draft_step <= 4:
		var m_name: String = run.minions[starter_minion_id]["name"]
		var tip := Label.new()
		tip.text = "为 [%s] 挑选第 %d / 4 张初始专属卡牌：" % [m_name, draft_step]
		main_container.add_child(tip)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		main_container.add_child(row)

		for option_i in range(3):
			var idx := (draft_step + option_i) % 4
			var card := RunState.create_card_from_pool(starter_minion_id, idx)
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(280, 150)
			btn.text = "%s\n费用: %d\n%s" % [card.card_name, card.cost, _format_card_desc(card)]
			btn.pressed.connect(func():
				run.master_deck.append(card)
				draft_step += 1
				if draft_step > 4:
					call_deferred("_show_map")
				else:
					call_deferred("_show_starter_draft")
			)
			row.add_child(btn)


# ==============================================================================
# 界面 2：16 节点《废墟图书馆》式多路地图
# ==============================================================================
func _show_map() -> void:
	current_screen = "map"
	stage_bg.color = Color(0.10, 0.13, 0.17)
	_clear_main()
	_add_top_bar("多路探索地图（16 节点 · 任意已解锁节点的相邻节点均可跳转）")

	# 爪牙状态与情感累计进度条
	var m_bar := Label.new()
	var parts: Array[String] = []
	for mid in run.minions.keys():
		var m: Dictionary = run.minions[mid]
		var cnt := run.get_minion_card_count(mid)
		var inv_cnt := run.get_inventory_minion_card_count(mid)
		var state_txt := "已出战" if cnt >= RunState.MIN_CARDS_PER_MINION else "未上场(需≥4卡)"
		parts.append("%s[%s·上场%d/背包%d | 情感:%d/%d | 装备:%d/3]" % [
			m["name"], state_txt, cnt, inv_cnt, m["emotion_total_points"], RunState.EXCLUSIVE_GEAR_THRESHOLD, m["equipments"].size()
		])
	m_bar.text = "队伍状态：" + "   ".join(parts)
	m_bar.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_container.add_child(m_bar)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 12)
	main_container.add_child(action_row)

	var btn_editor := Button.new()
	btn_editor.custom_minimum_size = Vector2(360, 48)
	btn_editor.text = "🃏 卡组编辑器（出战 %d 张 / 背包 %d 张）" % [run.master_deck.size(), run.card_inventory.size()]
	btn_editor.pressed.connect(func():
		editor_return_screen = "map"
		call_deferred("_show_deck_editor")
	)
	action_row.add_child(btn_editor)

	if run.last_notice != "":
		var lbl_notice := Label.new()
		lbl_notice.text = "提示：" + run.last_notice
		lbl_notice.add_theme_color_override("font_color", Color(0.55, 0.92, 0.65))
		lbl_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		action_row.add_child(lbl_notice)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_container.add_child(scroll)

	var map_vbox := VBoxContainer.new()
	map_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(map_vbox)

	# 按深度 0..7 分行展示所有节点
	for depth in range(8):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		map_vbox.add_child(row)

		var lbl_d := Label.new()
		lbl_d.text = "深度 %d：" % depth
		lbl_d.custom_minimum_size = Vector2(95, 0)
		row.add_child(lbl_d)

		for n in run.map_nodes:
			if n["depth"] != depth:
				continue
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(280, 76)
			var reachable := run.is_node_reachable(n["id"])
			var status_tag := ""
			if n["cleared"]:
				status_tag = " [已解锁·NPC可回访]" if n["type"] != "shop" else " [已解锁·可进商店]"
			elif reachable:
				status_tag = " [▶可前往]"
			else:
				status_tag = " [未解锁]"

			btn.text = "%s\n%s" % [n["name"], status_tag]
			btn.disabled = (not n["cleared"]) and (not reachable)
			btn.pressed.connect(_on_map_node_clicked.bind(n["id"]))
			row.add_child(btn)


func _on_map_node_clicked(node_id: String) -> void:
	var n := run.get_node_by_id(node_id)
	if n.is_empty():
		return
	active_node = n

	# 已通关的商店允许重复进入买卖；其他已通关节点保留 NPC 回访（不重复战斗）
	if n["cleared"]:
		if n["type"] == "shop":
			call_deferred("_show_shop")
		else:
			call_deferred("_show_npc_dialog", n["name"], n["npc"])
		return

	match n["type"]:
		"shop":
			n["unlocked"] = true
			n["cleared"] = true
			call_deferred("_show_shop")
		"event":
			n["unlocked"] = true
			n["cleared"] = true
			call_deferred("_show_event", n)
		"combat", "elite", "boss":
			call_deferred("_start_battle_for_node", n)


func _show_npc_dialog(title: String, npc_text: String) -> void:
	_clear_main()
	_add_top_bar("NPC 回访：" + title)
	var lbl := Label.new()
	lbl.text = "\n" + npc_text + "\n\n（已解锁节点仅保留剧情 NPC，不重复战斗）"
	main_container.add_child(lbl)
	var btn := Button.new()
	btn.text = "返回地图"
	btn.custom_minimum_size = Vector2(180, 50)
	btn.pressed.connect(func(): call_deferred("_show_map"))
	main_container.add_child(btn)


func _show_event(n: Dictionary) -> void:
	_clear_main()
	_add_top_bar("事件节点：" + n["name"])
	if n["id"] in run.triggered_events:
		_show_npc_dialog(n["name"], "该事件已被激活过，不再重复触发。")
		return
	run.triggered_events.append(n["id"])

	var lbl := Label.new()
	lbl.text = "你在节点 [%s] 遇到了奇遇，请选择一项奖励：" % n["name"]
	main_container.add_child(lbl)

	var btn1 := Button.new()
	btn1.text = "1. 搜刮遗物箱：获得 80 金币"
	btn1.custom_minimum_size = Vector2(460, 56)
	btn1.pressed.connect(func():
		run.gold += 80
		call_deferred("_show_map")
	)
	main_container.add_child(btn1)

	var btn2 := Button.new()
	btn2.text = "2. 休整包扎：牌手恢复 8 点生命"
	btn2.custom_minimum_size = Vector2(460, 56)
	btn2.pressed.connect(func():
		run.player_hp = mini(run.player_max_hp, run.player_hp + 8)
		call_deferred("_show_map")
	)
	main_container.add_child(btn2)

	var btn3 := Button.new()
	btn3.text = "3. 战意共鸣：全队爪牙情感累计 +3 点"
	btn3.custom_minimum_size = Vector2(460, 56)
	btn3.pressed.connect(func():
		for mid in run.minions.keys():
			run.minions[mid]["emotion_total_points"] += 3
		call_deferred("_show_map")
	)
	main_container.add_child(btn3)


# ==============================================================================
# 界面 3：商店（无限买卡包30 / 卖卡50% / 公共装备 / 遗物 / 专属装备定制250）
# ==============================================================================
func _show_shop() -> void:
	current_screen = "shop"
	stage_bg.color = Color(0.14, 0.12, 0.16)
	_clear_main()
	_add_top_bar("商店：" + active_node.get("name", "黑市"))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_container.add_child(scroll)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(vbox)

	if run.last_notice != "":
		var lbl_shop_notice := Label.new()
		lbl_shop_notice.text = "提示：" + run.last_notice
		lbl_shop_notice.add_theme_color_override("font_color", Color(0.55, 0.92, 0.65))
		vbox.add_child(lbl_shop_notice)

	# 1. 无限购买扩展卡包（30金币随机5张，统一放入背包）
	var lbl_pack := Label.new()
	lbl_pack.text = "【1. 扩展卡包（30 金币 / 无限购买，每次随机获得 5 张卡放入背包，在卡组编辑器凑满 ≥4 张即可激活新爪牙）】"
	vbox.add_child(lbl_pack)

	var pack_row := HBoxContainer.new()
	pack_row.add_theme_constant_override("separation", 10)
	vbox.add_child(pack_row)
	for mid in run.minions.keys():
		var m: Dictionary = run.minions[mid]
		var btn_p := Button.new()
		btn_p.text = "购买 [%s] 扩展包 (30G)" % m["name"]
		btn_p.disabled = run.gold < RunState.BOOSTER_PACK_PRICE
		btn_p.pressed.connect(func():
			btn_p.disabled = true
			run.gold -= RunState.BOOSTER_PACK_PRICE
			for _i in range(5):
				run.add_card_to_inventory(RunState.create_card_from_pool(mid, randi() % 4))
			run.last_notice = "已购买 [%s] 扩展包，5 张新卡已放入【背包】（当前背包共 %d 张）！" % [m["name"], run.card_inventory.size()]
			call_deferred("_show_shop")
		)
		pack_row.add_child(btn_p)

	# 2. 公共装备 & 遗物
	var lbl_gear := Label.new()
	lbl_gear.text = "【2. 公共装备（30–150G）与遗物（200–300G）】"
	vbox.add_child(lbl_gear)
	var gear_row := HBoxContainer.new()
	gear_row.add_theme_constant_override("separation", 10)
	vbox.add_child(gear_row)

	var btn_g1 := Button.new()
	btn_g1.text = "Lv.2 精钢护手(60G): 铁壁力量+1"
	btn_g1.disabled = run.gold < 60 or run.minions["minion_ironwall"]["equipments"].size() >= 3
	btn_g1.pressed.connect(func():
		run.gold -= 60
		run.minions["minion_ironwall"]["equipments"].append("精钢护手")
		run.minions["minion_ironwall"]["base_strength"] += 1
		call_deferred("_show_shop")
	)
	gear_row.add_child(btn_g1)

	var btn_g2 := Button.new()
	btn_g2.text = "Lv.5 泰坦重甲(150G): 全队爪牙最大HP+4"
	btn_g2.disabled = run.gold < 150
	btn_g2.pressed.connect(func():
		run.gold -= 150
		for mid in run.minions.keys():
			run.minions[mid]["max_hp"] += 4
		call_deferred("_show_shop")
	)
	gear_row.add_child(btn_g2)

	var btn_rel := Button.new()
	btn_rel.text = "遗物·演武怀表(220G): 战后金币+30%"
	btn_rel.disabled = run.gold < 220 or ("演武怀表" in run.relics)
	btn_rel.pressed.connect(func():
		run.gold -= 220
		run.relics.append("演武怀表")
		call_deferred("_show_shop")
	)
	gear_row.add_child(btn_rel)

	# 3. 专属装备定制（每商店限1次，每爪牙终生限1次，250G）
	var shop_id: String = active_node.get("id", "shop")
	var shop_used := shop_id in run.shop_custom_used_nodes
	var lbl_ex := Label.new()
	lbl_ex.text = "【3. 专属装备定制（250G · 情感累计 ≥ %d 点 · 本商店限1次，已用=%s）】" % [
		RunState.EXCLUSIVE_GEAR_THRESHOLD, "是" if shop_used else "否"
	]
	vbox.add_child(lbl_ex)
	var ex_row := HBoxContainer.new()
	ex_row.add_theme_constant_override("separation", 10)
	vbox.add_child(ex_row)
	for mid in run.minions.keys():
		var m: Dictionary = run.minions[mid]
		var btn_ex := Button.new()
		btn_ex.text = "定制 %s 专属(%d/%d情感)" % [m["name"], m["emotion_total_points"], RunState.EXCLUSIVE_GEAR_THRESHOLD]
		btn_ex.disabled = shop_used or m["has_exclusive"] or run.gold < RunState.CUSTOM_EXCLUSIVE_PRICE or m["emotion_total_points"] < RunState.EXCLUSIVE_GEAR_THRESHOLD
		btn_ex.pressed.connect(func():
			run.gold -= RunState.CUSTOM_EXCLUSIVE_PRICE
			m["has_exclusive"] = true
			m["equipments"].append(m["exclusive_name"])
			run.shop_custom_used_nodes.append(shop_id)
			call_deferred("_show_shop")
		)
		ex_row.add_child(btn_ex)

	# 4. 卖卡回收（50% 回收价：优先展示背包卡牌，同时支持出售出战卡组中超出4张下限的卡牌）
	var lbl_sell := Label.new()
	lbl_sell.text = "【4. 回收卡牌（按 50% 回收换金币；背包卡可自由卖出，出战卡需保留每名上场爪牙 ≥4 张）】"
	vbox.add_child(lbl_sell)
	var sell_grid := GridContainer.new()
	sell_grid.columns = 4
	sell_grid.add_theme_constant_override("h_separation", 8)
	sell_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(sell_grid)

	for c in run.card_inventory:
		var btn_inv := Button.new()
		btn_inv.text = "[背包] 卖 %s (+%dG)" % [c.card_name, c.get_sell_price()]
		btn_inv.disabled = not c.can_sell
		btn_inv.pressed.connect(func():
			btn_inv.disabled = true
			var card_idx := run.card_inventory.find(c)
			if card_idx != -1:
				run.gold += c.get_sell_price()
				run.card_inventory.remove_at(card_idx)
				run.last_notice = "已出售背包卡牌 [%s]，获得 %d 金币。" % [c.card_name, c.get_sell_price()]
			call_deferred("_show_shop")
		)
		sell_grid.add_child(btn_inv)

	for c in run.master_deck:
		var btn_s := Button.new()
		btn_s.text = "[出战] 卖 %s (+%dG)" % [c.card_name, c.get_sell_price()]
		btn_s.disabled = not run.can_sell_deck_card(c)
		btn_s.pressed.connect(func():
			btn_s.disabled = true
			var card_idx := run.master_deck.find(c)
			if card_idx != -1 and run.can_sell_deck_card(c):
				run.gold += c.get_sell_price()
				run.master_deck.remove_at(card_idx)
				run.last_notice = "已出售出战卡牌 [%s]，获得 %d 金币。" % [c.card_name, c.get_sell_price()]
			call_deferred("_show_shop")
		)
		sell_grid.add_child(btn_s)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 12)
	main_container.add_child(bottom_row)

	var btn_shop_editor := Button.new()
	btn_shop_editor.text = "🃏 打开卡组编辑器（出战 %d / 背包 %d）" % [run.master_deck.size(), run.card_inventory.size()]
	btn_shop_editor.custom_minimum_size = Vector2(360, 50)
	btn_shop_editor.pressed.connect(func():
		editor_return_screen = "shop"
		call_deferred("_show_deck_editor")
	)
	bottom_row.add_child(btn_shop_editor)

	var btn_back := Button.new()
	btn_back.text = "离开商店，返回地图"
	btn_back.custom_minimum_size = Vector2(220, 50)
	btn_back.pressed.connect(func(): call_deferred("_show_map"))
	bottom_row.add_child(btn_back)


# ==============================================================================
# 界面 3.5：卡组编辑器（出战卡组 <-> 背包；每名上场爪牙至少 4 张专属卡）
# ==============================================================================
func _show_deck_editor() -> void:
	current_screen = "deck_editor"
	stage_bg.color = Color(0.11, 0.14, 0.19)
	_clear_main()
	_add_top_bar("卡组编辑器（每名上场爪牙最少编入 %d 张专属卡 · 新获得卡牌均在背包）" % RunState.MIN_CARDS_PER_MINION)

	# 1. 各爪牙上场达标状态
	var status_parts: Array[String] = []
	for mid in run.minions.keys():
		var m: Dictionary = run.minions[mid]
		var deck_cnt := run.get_minion_card_count(mid)
		var inv_cnt := run.get_inventory_minion_card_count(mid)
		var tag := "未上场"
		if deck_cnt >= RunState.MIN_CARDS_PER_MINION:
			tag = "✓已激活出战"
		elif deck_cnt > 0:
			tag = "⚠不足%d张" % RunState.MIN_CARDS_PER_MINION
		status_parts.append("%s：上场 %d 张 [%s]（背包 %d 张）" % [m["name"], deck_cnt, tag, inv_cnt])

	var lbl_status := Label.new()
	lbl_status.text = " | ".join(status_parts)
	lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_container.add_child(lbl_status)

	# 2. 合法性校验提示
	var check := run.validate_deck()
	var is_valid: bool = check["ok"]
	var lbl_valid := Label.new()
	if is_valid:
		var active_arr: Array = check["active"]
		lbl_valid.text = "✓ 当前出战卡组合法（共 %d 名爪牙出战，总计 %d 张出战卡），点击卡牌可在出战卡组与背包间移动。" % [
			active_arr.size(), run.master_deck.size()
		]
		lbl_valid.add_theme_color_override("font_color", Color(0.50, 0.92, 0.60))
	else:
		lbl_valid.text = "✖ " + str(check["reason"])
		lbl_valid.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	lbl_valid.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_container.add_child(lbl_valid)

	# 3. 筛选条
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	main_container.add_child(filter_row)

	var filter_opts: Array = [
		["all", "全部"],
		["minion_ironwall", "铁壁卫士"],
		["minion_counter", "反制护卫"],
		["minion_support", "共鸣辅助"],
		["neutral", "通用/缴获卡"],
	]
	for opt in filter_opts:
		var f_key: String = opt[0]
		var f_label: String = opt[1]
		var btn_f := Button.new()
		btn_f.text = ("● " + f_label) if editor_filter == f_key else f_label
		btn_f.disabled = (editor_filter == f_key)
		btn_f.pressed.connect(func():
			editor_filter = f_key
			call_deferred("_show_deck_editor")
		)
		filter_row.add_child(btn_f)

	# 4. 左右双栏：左=出战卡组，右=背包
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	main_container.add_child(split)

	# --- 左栏：出战卡组 ---
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 8)
	split.add_child(left_col)

	var lbl_left := Label.new()
	lbl_left.text = "【出战卡组（%d 张）】点击卡牌 → 移回背包" % run.master_deck.size()
	lbl_left.add_theme_font_size_override("font_size", 22)
	left_col.add_child(lbl_left)

	var scroll_deck := ScrollContainer.new()
	scroll_deck.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_deck.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(scroll_deck)

	var deck_list := VBoxContainer.new()
	deck_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_list.add_theme_constant_override("separation", 6)
	scroll_deck.add_child(deck_list)

	var shown_deck := 0
	for c in run.master_deck:
		if not _card_matches_filter(c, editor_filter):
			continue
		shown_deck += 1
		var btn_d := Button.new()
		btn_d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_d.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn_d.text = "[%s] %s | 费:%d %s  → 移回背包" % [
			_get_card_owner_label(c), c.card_name, c.cost, _format_card_desc(c)
		]
		btn_d.pressed.connect(func():
			btn_d.disabled = true
			run.move_card_to_inventory(c)
			call_deferred("_show_deck_editor")
		)
		deck_list.add_child(btn_d)

	if shown_deck == 0:
		var empty_d := Label.new()
		empty_d.text = "（当前筛选下出战卡组为空）"
		deck_list.add_child(empty_d)

	# --- 右栏：卡牌背包 ---
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 8)
	split.add_child(right_col)

	var lbl_right := Label.new()
	lbl_right.text = "【卡牌背包（%d 张）】点击卡牌 ← 编入出战" % run.card_inventory.size()
	lbl_right.add_theme_font_size_override("font_size", 22)
	right_col.add_child(lbl_right)

	var scroll_inv := ScrollContainer.new()
	scroll_inv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_inv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(scroll_inv)

	var inv_list := VBoxContainer.new()
	inv_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_list.add_theme_constant_override("separation", 6)
	scroll_inv.add_child(inv_list)

	var shown_inv := 0
	for c in run.card_inventory:
		if not _card_matches_filter(c, editor_filter):
			continue
		shown_inv += 1
		var btn_i := Button.new()
		btn_i.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_i.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn_i.text = "← 编入出战  [%s] %s | 费:%d %s" % [
			_get_card_owner_label(c), c.card_name, c.cost, _format_card_desc(c)
		]
		btn_i.pressed.connect(func():
			btn_i.disabled = true
			run.move_card_to_deck(c)
			call_deferred("_show_deck_editor")
		)
		inv_list.add_child(btn_i)

	if shown_inv == 0:
		var empty_i := Label.new()
		empty_i.text = "（当前筛选下背包为空；战后掉落与商店买包的新卡会自动进入此处）"
		empty_i.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inv_list.add_child(empty_i)

	# 5. 底部快捷操作与返回按钮
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	main_container.add_child(footer)

	var incomplete_arr: Array = check["incomplete"]
	var btn_recall := Button.new()
	btn_recall.text = "一键撤回不足 %d 张的爪牙卡" % RunState.MIN_CARDS_PER_MINION
	btn_recall.custom_minimum_size = Vector2(280, 48)
	btn_recall.disabled = incomplete_arr.is_empty()
	btn_recall.pressed.connect(func():
		btn_recall.disabled = true
		run.recall_incomplete_minions_to_inventory()
		call_deferred("_show_deck_editor")
	)
	footer.add_child(btn_recall)

	var btn_done := Button.new()
	btn_done.text = "完成编辑，返回商店" if editor_return_screen == "shop" else "完成编辑，返回地图"
	btn_done.custom_minimum_size = Vector2(260, 48)
	btn_done.disabled = not is_valid
	btn_done.pressed.connect(func():
		run.last_notice = "出战卡组已更新（%d 名爪牙出战，共 %d 张卡）。" % [run.get_active_minion_ids().size(), run.master_deck.size()]
		if editor_return_screen == "shop":
			call_deferred("_show_shop")
		else:
			call_deferred("_show_map")
	)
	footer.add_child(btn_done)


func _card_matches_filter(c: CardData, f_key: String) -> bool:
	if f_key == "all":
		return true
	if f_key == "neutral":
		return c.owner_minion_id == ""
	return c.owner_minion_id == f_key


func _get_card_owner_label(c: CardData) -> String:
	if c.owner_minion_id == "":
		return "通用"
	if run.minions.has(c.owner_minion_id):
		return run.minions[c.owner_minion_id]["name"]
	return c.owner_minion_id


# ==============================================================================
# 界面 4：多爪牙战斗（支持 1-3 名已激活爪牙同场 + 怪物单独意图 + 三阶段锁血 Boss）
# ==============================================================================
func _start_battle_for_node(node: Dictionary) -> void:
	var check := run.validate_deck()
	if not check["ok"]:
		run.last_notice = str(check["reason"])
		editor_return_screen = "map"
		call_deferred("_show_deck_editor")
		return
	current_screen = "battle"
	battle_finished = false
	battle_logs.clear()
	player_block = 0

	# 初始化所有已激活（卡数>=4）的爪牙（每战状态重置，保留永久装备/属性）
	battle_minions.clear()
	for mid in run.get_active_minion_ids():
		var cfg: Dictionary = run.minions[mid]
		battle_minions.append({
			"id": mid,
			"name": cfg["name"],
			"hp": cfg["max_hp"],
			"max_hp": cfg["max_hp"],
			"block": 0,
			"strength": cfg["base_strength"],
			"def_growth": 2 if (mid == "minion_ironwall" and cfg["has_exclusive"]) else 0,
			"revive_cd": 0,
			"emotion": EmotionManager.new(),
			"burn": 0,
			"has_exclusive": cfg["has_exclusive"],
		})

	# 根据节点配置敌人（支持复用小怪填充）
	var tier: String = node.get("enemy_tier", "mob_a")
	is_boss_battle = (tier == "boss")
	is_elite_battle = tier.begins_with("elite")
	enemy_phase = 1
	enemy_block = 0
	enemy_strength = 0
	enemy_name = node["name"]

	if is_boss_battle:
		enemy_max_hp = 60
	elif is_elite_battle:
		enemy_max_hp = 36
	else:
		enemy_max_hp = 22 + int(node["depth"]) * 3
	enemy_hp = enemy_max_hp

	battle_deck = DeckManager.new()
	battle_deck.setup_battle_deck(run.master_deck)
	_blog("[color=cyan]=== 遭遇 %s（HP:%d）！我方 %d 名爪牙同时上场 ===[/color]" % [enemy_name, enemy_hp, battle_minions.size()])
	_battle_start_player_turn()


func _battle_start_player_turn() -> void:
	player_block = 0
	enemy_block = 0
	var e3_count := 0
	var e5_count := 0

	for m in battle_minions:
		m["block"] = 0
		if m["id"] == "minion_support" and m["has_exclusive"] and m["revive_cd"] == 0:
			player_block += 3
		if m["revive_cd"] > 0:
			m["revive_cd"] -= 1
			if m["revive_cd"] == 0:
				m["hp"] = m["max_hp"]
				_blog("[color=lime]%s 复活重返战场！[/color]" % m["name"])
		if m["revive_cd"] == 0:
			var emo: EmotionManager = m["emotion"]
			e3_count += emo.get_extra_draw()
			e5_count += emo.get_extra_energy()

	battle_deck.start_turn(e3_count, e5_count)
	_load_enemy_actions()
	_render_battle_ui()


func _load_enemy_actions() -> void:
	enemy_slots.clear()
	enemy_slot_pointer = 0

	if is_boss_battle:
		if enemy_phase == 1:
			enemy_slots.append(_make_enemy_card("重斩", [DiceData.DiceType.ATTACK, 6]))
			enemy_slots.append(_make_enemy_card("暗盾", [DiceData.DiceType.DEFENSE, 5]))
		elif enemy_phase == 2:
			var u := _make_enemy_card("★深渊震荡(全场大招)", [DiceData.DiceType.ATTACK, 9])
			u.is_mass_attack = true
			enemy_slots.append(u)
			enemy_slots.append(_make_enemy_card("连环斩", [DiceData.DiceType.ATTACK, 7]))
		else:
			var u3 := _make_enemy_card("★终焉审判(终局大招)", [DiceData.DiceType.ATTACK, 11])
			u3.is_mass_attack = true
			enemy_slots.append(u3)
			enemy_slots.append(_make_enemy_card("绝望重击", [DiceData.DiceType.ATTACK, 8]))
	else:
		var base_val := 5 + int(active_node.get("depth", 1))
		enemy_slots.append(_make_enemy_card("猛击", [DiceData.DiceType.ATTACK, base_val]))
		if is_elite_battle:
			enemy_slots.append(_make_enemy_card("反制架势", [DiceData.DiceType.COUNTER, base_val + 1]))

	# 怪物单独意图（本版全部怪物均可带单独意图，不可拼点）
	enemy_intent = EnemyIntentData.new()
	enemy_intent.intent_name = "深渊压迫" if is_boss_battle else "蓄力灼烧"
	enemy_intent.intent_type = EnemyIntentData.IntentType.APPLY_STATUS
	enemy_intent.status_id = "burn"
	enemy_intent.value = 2 if is_boss_battle else 1


func _render_battle_ui() -> void:
	if is_boss_battle and enemy_phase == 2:
		stage_bg.color = Color(0.24, 0.12, 0.24)
	elif is_boss_battle and enemy_phase == 3:
		stage_bg.color = Color(0.32, 0.08, 0.08)
	else:
		stage_bg.color = Color(0.11, 0.14, 0.20)

	_clear_main()
	var title := "战斗：%s" % enemy_name
	if is_boss_battle:
		title += "  【单舞台阶段 %d / 3】" % enemy_phase
	_add_top_bar(title)

	# 左右状态区
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	main_container.add_child(row)

	var left_lbl := Label.new()
	left_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m_lines := "【牌手】HP:%d/%d 格挡:%d\n" % [run.player_hp, run.player_max_hp, player_block]
	for m in battle_minions:
		var emo: EmotionManager = m["emotion"]
		var st := "复活倒计时:%d" % m["revive_cd"] if m["revive_cd"] > 0 else "存活"
		m_lines += "• %s(%s) HP:%d/%d 格挡:%d 力量:%d 防长:+%d Lv.%d\n" % [
			m["name"], st, m["hp"], m["max_hp"], m["block"], m["strength"], m["def_growth"], emo.level
		]
	left_lbl.text = m_lines
	row.add_child(left_lbl)

	var right_lbl := Label.new()
	right_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var e_lines := "【%s】HP:%d/%d 格挡:%d\n拼点槽：\n" % [enemy_name, enemy_hp, enemy_max_hp, enemy_block]
	for i in range(enemy_slots.size()):
		var mk := "▶ " if i == enemy_slot_pointer else "   "
		e_lines += "%s[%d] %s %s\n" % [mk, i + 1, enemy_slots[i].card_name, _format_card_desc(enemy_slots[i])]
	if enemy_intent != null:
		e_lines += enemy_intent.get_summary()
	right_lbl.text = e_lines
	row.add_child(right_lbl)

	# 日志
	var rlog := RichTextLabel.new()
	rlog.bbcode_enabled = true
	rlog.scroll_following = true
	rlog.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for line in battle_logs:
		rlog.append_text(line + "\n")
	main_container.add_child(rlog)

	# 控制条
	var bar := HBoxContainer.new()
	main_container.add_child(bar)
	var lbl_e := Label.new()
	lbl_e.text = "费用:%d | 抽牌堆:%d | 弃牌堆:%d | 回合:%d" % [
		battle_deck.current_energy, battle_deck.draw_pile.size(), battle_deck.discard_pile.size(), battle_deck.turn_number
	]
	lbl_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(lbl_e)

	if not battle_finished:
		var btn_end := Button.new()
		btn_end.text = "结束回合（自动保留前2张）"
		btn_end.custom_minimum_size = Vector2(280, 48)
		btn_end.pressed.connect(func(): call_deferred("_battle_end_player_turn"))
		bar.add_child(btn_end)
	else:
		var btn_next := Button.new()
		btn_next.text = "领取奖励并返回地图" if enemy_hp <= 0 else "重新开始 Demo"
		btn_next.custom_minimum_size = Vector2(240, 48)
		btn_next.pressed.connect(func(): call_deferred("_finish_battle_and_exit"))
		bar.add_child(btn_next)

	# 手牌区
	var hand_row := HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 8)
	main_container.add_child(hand_row)

	var dead_ids: Array[String] = []
	for m in battle_minions:
		if m["revive_cd"] > 0:
			dead_ids.append(m["id"])

	for i in range(battle_deck.hand.size()):
		var c := battle_deck.hand[i]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(195, 120)
		var chk := battle_deck.can_play_card(c, dead_ids)
		btn.disabled = battle_finished or (not chk["ok"])
		btn.text = "%s\n费:%d\n%s" % [c.card_name, c.cost, _format_card_desc(c)]
		btn.pressed.connect(func(): call_deferred("_battle_play_card", i))
		hand_row.add_child(btn)


func _battle_play_card(idx: int) -> void:
	var dead_ids: Array[String] = []
	for m in battle_minions:
		if m["revive_cd"] > 0:
			dead_ids.append(m["id"])

	var res := battle_deck.play_card_from_hand(idx, dead_ids)
	if not res["ok"]:
		return
	var card: CardData = res["card"]

	# 找到对应出战爪牙（通用卡默认由首个存活爪牙打出）
	var actor: Dictionary = _find_actor_for_card(card)
	if actor.is_empty():
		return
	var emo: EmotionManager = actor["emotion"]

	if not card.needs_clash:
		if card.id == "sp_dead":
			player_block += 6
			_blog("[color=cyan]打出 [%s]：牌手格挡+6[/color]" % card.card_name)
		else:
			actor["block"] += 4
			if card.can_trigger_awakening(emo.level):
				actor["strength"] += 2
				actor["def_growth"] += 1
				_blog("[color=gold]★ %s 触发觉醒 [%s]：力量+2、防御成长+1！[/color]" % [actor["name"], card.card_name])
			else:
				_blog("打出 [%s]（情感未达标，仅生效基础格挡+4）" % card.card_name)
		_check_battle_state()
		_render_battle_ui()
		return

	if enemy_slots.is_empty():
		for d in card.dice_list:
			if d.dice_type == DiceData.DiceType.ATTACK:
				_hit_enemy(d.fixed_value + actor["strength"])
			elif d.dice_type == DiceData.DiceType.DEFENSE:
				actor["block"] += d.fixed_value + actor["def_growth"]
		_blog("[color=lime]敌方空槽！%s 打出 [%s] 直接命中！[/color]" % [actor["name"], card.card_name])
		_check_battle_state()
		_render_battle_ui()
		return

	var e_card := enemy_slots[enemy_slot_pointer]
	var mods := emo.get_emotion_modifiers()
	var c_res := ClashResolver.resolve_card_clash(
		card, e_card,
		actor["strength"] + mods["attack_roll_bonus"],
		actor["def_growth"] + mods["all_roll_bonus"],
		enemy_strength, 0
	)
	for step in c_res["steps"]:
		if step["outcome"] == "a_win":
			emo.record_clash(true)
			if step["block_to_a"] > 0:
				actor["block"] += step["block_to_a"]
				if actor["id"] == "minion_ironwall":
					actor["def_growth"] += 1
				_hp_remove_enemy(step["hp_remove_to_b"])
				_blog("[color=lime]%s 防御胜(%d vs %d)：格挡+%d，生命移除-%d[/color]" % [actor["name"], step["val_a"], step["val_b"], step["block_to_a"], step["hp_remove_to_b"]])
			else:
				_hit_enemy(step["damage_to_b"])
				_blog("[color=lime]%s 拼点胜(%d vs %d)：造成 %d 伤害[/color]" % [actor["name"], step["val_a"], step["val_b"], step["damage_to_b"]])
		elif step["outcome"] == "b_win":
			emo.record_clash(false)
			if step["damage_to_a"] > 0:
				_hit_minion(actor, step["damage_to_a"])
				_blog("[color=salmon]%s 拼点败(%d vs %d)：受伤 %d[/color]" % [actor["name"], step["val_a"], step["val_b"], step["damage_to_a"]])

	for extra in c_res["unopposed"]:
		if extra["side"] == "a":
			var ex_dice: DiceData = extra["dice"]
			var ex_val: int = extra["final_value"]
			if ex_dice.dice_type == DiceData.DiceType.ATTACK or ex_dice.dice_type == DiceData.DiceType.COUNTER:
				_hit_enemy(ex_val)
				_blog("[color=lime]%s 追加单方面命中(%s)：造成 %d 伤害[/color]" % [actor["name"], ex_dice.get_type_name(), ex_val])
			elif ex_dice.dice_type == DiceData.DiceType.DEFENSE:
				actor["block"] += ex_val
				_blog("[color=cyan]%s 追加防御：格挡+%d[/color]" % [actor["name"], ex_val])

	var q := ClashResolver.advance_slot_queue(enemy_slots, enemy_slot_pointer, c_res["b_card_disappear"])
	enemy_slot_pointer = q["next_pointer"]
	_check_battle_state()
	_render_battle_ui()


func _battle_end_player_turn() -> void:
	var retain: Array[int] = []
	for i in range(mini(2, battle_deck.hand.size())):
		retain.append(i)
	battle_deck.end_turn(retain)

	# 敌方未拼点卡依次结算
	for e_card in enemy_slots:
		if e_card.is_mass_attack:
			_blog("[color=red]⚠ %s 发动全场大招 [%s]！与所有存活爪牙拼点！[/color]" % [enemy_name, e_card.card_name])
			for m in battle_minions:
				if m["revive_cd"] == 0:
					var u := ClashResolver.resolve_unilateral_attack(e_card.dice_list, m["strength"], enemy_strength)
					_hit_minion(m, u["total_damage"])
					_blog("  %s 以力量(%d)拼点，受伤 %d" % [m["name"], m["strength"], u["total_damage"]])
			_hit_player(4)
		else:
			var target := _first_alive_minion()
			if not target.is_empty():
				var u := ClashResolver.resolve_unilateral_attack(e_card.dice_list, target["strength"], enemy_strength)
				_hit_minion(target, u["total_damage"])
				_blog("  %s 未拼点 [%s] 击中 %s 受伤 %d" % [enemy_name, e_card.card_name, target["name"], u["total_damage"]])
			else:
				_hit_player(6)
				_blog("  [color=red]空槽！%s 直接命中牌手受伤 6[/color]" % enemy_name)

	# 执行不可拼点的单独意图
	if enemy_intent != null:
		_blog("  [color=yellow]%s[/color]" % enemy_intent.get_summary())
		var intent_target := _first_alive_minion()
		if not intent_target.is_empty() and enemy_intent.intent_type == EnemyIntentData.IntentType.APPLY_STATUS:
			intent_target["burn"] += enemy_intent.value

	# 燃烧结算
	for m in battle_minions:
		if m["revive_cd"] == 0 and m["burn"] > 0:
			_hit_minion(m, m["burn"])
			m["burn"] = maxi(0, m["burn"] - 1)

	_check_battle_state()
	if not battle_finished:
		_battle_start_player_turn()
	else:
		_render_battle_ui()


func _hit_enemy(dmg: int) -> void:
	var ab := mini(enemy_block, dmg)
	enemy_block -= ab
	_hp_remove_enemy(dmg - ab)


func _hp_remove_enemy(amt: int) -> void:
	enemy_hp = maxi(0, enemy_hp - amt)
	if is_boss_battle:
		if enemy_phase == 1 and enemy_hp <= 40:
			enemy_hp = 40
			enemy_phase = 2
			_blog("[color=magenta]★★★ Boss 锁血进入二阶段！清除负面 + 舞台切换二阶段！★★★[/color]")
		elif enemy_phase == 2 and enemy_hp <= 20:
			enemy_hp = 20
			enemy_phase = 3
			_blog("[color=red]★★★ Boss 锁血进入三阶段终局！舞台高潮开启！★★★[/color]")


func _hit_minion(m: Dictionary, dmg: int) -> void:
	if dmg <= 0 or m["revive_cd"] > 0:
		return
	var ab := mini(m["block"], dmg)
	m["block"] -= ab
	m["hp"] = maxi(0, m["hp"] - (dmg - ab))
	if m["hp"] <= 0:
		m["revive_cd"] = 2
		_blog("[color=red]✖ %s 阵亡，2回合后复活[/color]" % m["name"])


func _hit_player(dmg: int) -> void:
	var ab := mini(player_block, dmg)
	player_block -= ab
	run.player_hp = maxi(0, run.player_hp - (dmg - ab))


func _check_battle_state() -> void:
	if enemy_hp <= 0:
		battle_finished = true
		_blog("[color=gold]🏆 战斗胜利！[/color]")
	elif run.player_hp <= 0:
		battle_finished = true
		_blog("[color=red]💀 牌手生命归零，挑战失败！[/color]")


func _finish_battle_and_exit() -> void:
	if run.player_hp <= 0:
		run = RunState.new()
		draft_step = 0
		_show_starter_draft()
		return

	# 结算战后金币、情感累计、卡牌掉落（出战爪牙数 * 2）
	active_node["unlocked"] = true
	active_node["cleared"] = true

	var base_gold := 120 if is_boss_battle else (80 if is_elite_battle else 45)
	if "演武怀表" in run.relics:
		base_gold = int(round(base_gold * 1.3))
	run.gold += base_gold

	for m in battle_minions:
		var emo: EmotionManager = m["emotion"]
		run.minions[m["id"]]["emotion_total_points"] += emo.total_levels_gained_in_battle

	# 战后掉落：出战爪牙数 * 2 张卡（统一放入背包，可在卡组编辑器中编入上场）
	var drop_count := battle_minions.size() * 2
	for i in range(drop_count):
		if i % 2 == 0:
			var m_pick: Dictionary = battle_minions[i % battle_minions.size()]
			run.add_card_to_inventory(RunState.create_card_from_pool(m_pick["id"], randi() % 4))
		else:
			run.add_card_to_inventory(RunState.create_card_from_pool("", randi() % 2))

	run.last_notice = "战斗胜利！获得 %d 金币，掉落 %d 张新卡已放入【背包】（可在卡组编辑器中编入出战）。" % [base_gold, drop_count]
	_show_map()


func _find_actor_for_card(card: CardData) -> Dictionary:
	for m in battle_minions:
		if m["id"] == card.owner_minion_id and m["revive_cd"] == 0:
			return m
	return _first_alive_minion()


func _first_alive_minion() -> Dictionary:
	for m in battle_minions:
		if m["revive_cd"] == 0:
			return m
	return battle_minions[0] if not battle_minions.is_empty() else {}


func _make_enemy_card(cname: String, pair: Array) -> CardData:
	var c := CardData.new()
	c.card_name = cname
	var d := DiceData.new()
	d.dice_type = pair[0]
	d.fixed_value = pair[1]
	c.dice_list.append(d)
	return c


func _format_card_desc(c: CardData) -> String:
	if not c.needs_clash:
		return "[非拼点/觉醒]"
	var parts: Array[String] = []
	for d in c.dice_list:
		parts.append("%s%d" % [d.get_type_name(), d.fixed_value])
	return "[" + " / ".join(parts) + "]"


func _blog(t: String) -> void:
	battle_logs.append(t)
