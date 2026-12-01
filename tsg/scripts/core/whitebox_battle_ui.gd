extends Control
## 可点击游玩的白盒战斗场景（零美术素材，纯代码生成 UI）
## 使用方法：
## 1. 在 Godot 4 中新建场景，根节点选择 "User Interface" (Control)
## 2. 将本脚本挂载到该 Control 根节点上，Ctrl+S 保存
## 3. 按 F6 运行当前场景，即可直接用鼠标点选出牌、拼点、体验三阶段锁血 Boss 战！

# ================= 战斗状态数据 =================
var player_hp: int = 30
var player_max_hp: int = 30
var player_block: int = 0

# 我方防御成长流爪牙：铁壁卫士
var minion_id: String = "minion_ironwall"
var minion_name: String = "铁壁卫士"
var minion_hp: int = 18
var minion_max_hp: int = 18
var minion_block: int = 0
var minion_strength: int = 3
var minion_defense_growth: int = 0  ## 防御拼点胜利带来的本场防御点数永久成长
var minion_revive_countdown: int = 0  ## >0 表示阵亡倒计时中
var minion_awakened: bool = false
var minion_super_awakened: bool = false
var minion_burn: int = 0
var minion_bleed: int = 0

# 三阶段锁血 Boss
var boss_name: String = "深渊演武者"
var boss_hp: int = 60
var boss_max_hp: int = 60
var boss_block: int = 0
var boss_phase: int = 1  ## 1(锁血40) -> 2(锁血20) -> 3(无锁血)
var boss_burn: int = 0
var boss_bleed: int = 0
var boss_strength: int = 0
var boss_slots: Array[CardData] = []
var boss_slot_pointer: int = 0
var boss_current_intent: EnemyIntentData = null

# 转阶段召唤的小怪（白盒先支持 1 名场内小怪）
var mob_alive: bool = false
var mob_name: String = "深渊侍从"
var mob_hp: int = 0
var mob_attack_val: int = 5

# 核心管理器
var emotion := EmotionManager.new()
var deck := DeckManager.new()
var battle_over: bool = false

# ================= UI 节点引用 =================
var stage_bg: ColorRect
var lbl_stage_banner: Label
var lbl_player_info: Label
var lbl_minion_info: Label
var lbl_boss_info: Label
var lbl_boss_slots: Label
var lbl_boss_intent: Label
var lbl_energy: Label
var hand_container: HBoxContainer
var btn_end_turn: Button
var btn_restart: Button
var log_box: RichTextLabel


func _ready() -> void:
	_setup_window_and_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_start_new_battle()


func _setup_window_and_theme() -> void:
	# 自动适配大窗口并居中（支持高分屏清晰缩放）
	var win := get_window()
	if win != null:
		var screen_rect := DisplayServer.screen_get_usable_rect()
		var target_w := mini(1600, int(screen_rect.size.x * 0.88))
		var target_h := mini(960, int(screen_rect.size.y * 0.88))
		win.size = Vector2i(target_w, target_h)
		win.position = screen_rect.position + (screen_rect.size - win.size) / 2
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND

	# 统一调大全局默认字号
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 22
	theme = ui_theme


func _build_ui() -> void:
	# 1. 单舞台背景（随 Boss 三阶段变色模拟光影演进）
	stage_bg = ColorRect.new()
	stage_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_bg.color = Color(0.12, 0.15, 0.22)
	add_child(stage_bg)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.offset_left = 28
	root_vbox.offset_right = -28
	root_vbox.offset_top = 20
	root_vbox.offset_bottom = -20
	root_vbox.add_theme_constant_override("separation", 14)
	add_child(root_vbox)

	# 顶部舞台阶段横幅
	lbl_stage_banner = Label.new()
	lbl_stage_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_stage_banner.add_theme_font_size_override("font_size", 30)
	root_vbox.add_child(lbl_stage_banner)

	# 中上部：左右双方状态面板
	var actors_hbox := HBoxContainer.new()
	actors_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actors_hbox.size_flags_stretch_ratio = 1.25
	actors_hbox.add_theme_constant_override("separation", 18)
	root_vbox.add_child(actors_hbox)

	# 左侧：牌手 + 爪牙
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actors_hbox.add_child(left_panel)
	var left_margin := _make_margin(left_panel, 14)
	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 10)
	left_margin.add_child(left_vbox)
	lbl_player_info = Label.new()
	lbl_player_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_player_info.add_theme_font_size_override("font_size", 24)
	left_vbox.add_child(lbl_player_info)
	lbl_minion_info = Label.new()
	lbl_minion_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_vbox.add_child(lbl_minion_info)

	# 右侧：Boss + 拼点槽 + 单独意图
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actors_hbox.add_child(right_panel)
	var right_margin := _make_margin(right_panel, 14)
	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 8)
	right_margin.add_child(right_vbox)
	lbl_boss_info = Label.new()
	lbl_boss_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_boss_info.add_theme_font_size_override("font_size", 24)
	right_vbox.add_child(lbl_boss_info)
	lbl_boss_slots = Label.new()
	lbl_boss_slots.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_vbox.add_child(lbl_boss_slots)
	lbl_boss_intent = Label.new()
	lbl_boss_intent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_boss_intent.add_theme_color_override("font_color", Color(1.0, 0.72, 0.35))
	right_vbox.add_child(lbl_boss_intent)

	# 中部：战斗结算日志
	var log_panel := PanelContainer.new()
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_panel.size_flags_stretch_ratio = 1.35
	root_vbox.add_child(log_panel)
	var log_margin := _make_margin(log_panel, 12)
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 20)
	log_margin.add_child(log_box)

	# 下部控制条（费用 + 结束回合 + 重开）
	var bar_hbox := HBoxContainer.new()
	bar_hbox.add_theme_constant_override("separation", 14)
	root_vbox.add_child(bar_hbox)
	lbl_energy = Label.new()
	lbl_energy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_energy.add_theme_font_size_override("font_size", 24)
	bar_hbox.add_child(lbl_energy)

	btn_end_turn = Button.new()
	btn_end_turn.text = "结束回合（自动保留前2张手牌）"
	btn_end_turn.custom_minimum_size = Vector2(340, 52)
	btn_end_turn.pressed.connect(_on_end_turn_pressed)
	bar_hbox.add_child(btn_end_turn)

	btn_restart = Button.new()
	btn_restart.text = "重新开战"
	btn_restart.custom_minimum_size = Vector2(130, 52)
	btn_restart.pressed.connect(_start_new_battle)
	bar_hbox.add_child(btn_restart)

	# 底部：可点击手牌区
	var hand_scroll := ScrollContainer.new()
	hand_scroll.custom_minimum_size = Vector2(0, 180)
	root_vbox.add_child(hand_scroll)
	hand_container = HBoxContainer.new()
	hand_container.add_theme_constant_override("separation", 12)
	hand_scroll.add_child(hand_container)


func _make_margin(parent: Control, pad: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", pad)
	m.add_theme_constant_override("margin_right", pad)
	m.add_theme_constant_override("margin_top", pad)
	m.add_theme_constant_override("margin_bottom", pad)
	parent.add_child(m)
	return m


# ================= 初始化与回合流程 =================
func _start_new_battle() -> void:
	battle_over = false
	player_hp = player_max_hp
	player_block = 0

	minion_hp = minion_max_hp
	minion_block = 0
	minion_strength = 3
	minion_defense_growth = 0
	minion_revive_countdown = 0
	minion_awakened = false
	minion_super_awakened = false
	minion_burn = 0
	minion_bleed = 0

	boss_hp = boss_max_hp
	boss_block = 0
	boss_phase = 1
	boss_burn = 0
	boss_bleed = 0
	boss_strength = 0
	mob_alive = false
	mob_hp = 0

	emotion = EmotionManager.new()
	deck = DeckManager.new()
	deck.setup_battle_deck(_create_starter_deck())

	log_box.clear()
	_log("[color=cyan]=== 战斗开始！单舞台一阶段：常态试探 ===[/color]")
	_start_player_turn()


func _start_player_turn() -> void:
	if battle_over:
		return

	# 格挡每回合清零
	player_block = 0
	minion_block = 0
	boss_block = 0

	# 爪牙阵亡倒计时推进（2 回合复活）
	if minion_revive_countdown > 0:
		minion_revive_countdown -= 1
		if minion_revive_countdown == 0:
			minion_hp = minion_max_hp
			_log("[color=lime]%s 倒计时结束，满血复活重返战场！[/color]" % minion_name)
		else:
			_log("[color=gray]%s 复活倒计时剩余 %d 回合...[/color]" % [minion_name, minion_revive_countdown])

	# 抽牌与恢复费用
	var e3 := 1 if (minion_revive_countdown == 0 and emotion.level >= 3) else 0
	var e5 := 1 if (minion_revive_countdown == 0 and emotion.level >= 5) else 0
	deck.start_turn(e3, e5)

	# 预加载本回合 Boss 拼点槽与单独意图
	_load_boss_turn_actions()

	_log("\n[color=yellow]--- 第 %d 回合开始（费用 %d，手牌 %d 张）---[/color]" % [
		deck.turn_number, deck.current_energy, deck.hand.size()
	])
	_refresh_ui()


func _load_boss_turn_actions() -> void:
	boss_slots.clear()
	boss_slot_pointer = 0

	# 根据 Boss 阶段生成拼点槽预加载卡牌（1阶段2槽，2/3阶段3槽）
	if boss_phase == 1:
		boss_slots.append(_make_card("b_atk1", "重斩", 0, [_make_dice(DiceData.DiceType.ATTACK, 6)]))
		boss_slots.append(_make_card("b_def1", "暗盾反击", 0, [
			_make_dice(DiceData.DiceType.DEFENSE, 5),
			_make_dice(DiceData.DiceType.COUNTER, 6),
		]))
	elif boss_phase == 2:
		# 二阶段首张为始终可见的特殊大招
		var ult := _make_card("b_ult2", "★深渊震荡(全场大招)", 0, [_make_dice(DiceData.DiceType.ATTACK, 9)])
		ult.is_mass_attack = true
		ult.is_face_down = false
		boss_slots.append(ult)
		boss_slots.append(_make_card("b_atk2", "连环撕裂", 0, [
			_make_dice(DiceData.DiceType.ATTACK, 6),
			_make_dice(DiceData.DiceType.ATTACK, 5),
		]))
		boss_slots.append(_make_card("b_cnt2", "深渊反制", 0, [_make_dice(DiceData.DiceType.COUNTER, 7)]))
	else:
		var ult3 := _make_card("b_ult3", "★终焉审判(终局全场大招)", 0, [_make_dice(DiceData.DiceType.ATTACK, 12)])
		ult3.is_mass_attack = true
		ult3.is_face_down = false
		boss_slots.append(ult3)
		boss_slots.append(_make_card("b_atk3", "绝望双斩", 0, [
			_make_dice(DiceData.DiceType.ATTACK, 8),
			_make_dice(DiceData.DiceType.ATTACK, 7),
		]))
		boss_slots.append(_make_card("b_def3", "绝境壁垒", 0, [_make_dice(DiceData.DiceType.DEFENSE, 8)]))

	# 怪物单独意图（不可拼点，固定在敌方回合发动）
	boss_current_intent = EnemyIntentData.new()
	if boss_phase == 1:
		boss_current_intent.intent_name = "余烬凝视"
		boss_current_intent.intent_type = EnemyIntentData.IntentType.APPLY_STATUS
		boss_current_intent.status_id = "burn"
		boss_current_intent.value = 2
	elif boss_phase == 2:
		boss_current_intent.intent_name = "战意沸腾"
		boss_current_intent.intent_type = EnemyIntentData.IntentType.BUFF_SELF
		boss_current_intent.status_id = "strength"
		boss_current_intent.value = 1
	else:
		boss_current_intent.intent_name = "终局威压"
		boss_current_intent.intent_type = EnemyIntentData.IntentType.UNILATERAL_ATTACK
		boss_current_intent.value = 6


# ================= 玩家出牌与拼点结算 =================
func _on_card_clicked(hand_index: int) -> void:
	if battle_over:
		return

	var dead_ids: Array[String] = []
	if minion_revive_countdown > 0:
		dead_ids.append(minion_id)

	var play_res := deck.play_card_from_hand(hand_index, dead_ids)
	if not play_res["ok"]:
		_log("[color=orange]无法打出：%s[/color]" % play_res["reason"])
		return

	var card: CardData = play_res["card"]

	# 分支 A：非拼点牌（觉醒、超觉醒、功能牌）
	if not card.needs_clash:
		_resolve_non_clash_card(card)
		_check_battle_end()
		_refresh_ui()
		return

	# 分支 B：拼点牌 -> 只能拼敌方当前指针槽位；若敌方无槽位则直接造成伤害（空槽）
	if boss_slots.is_empty():
		_log("[color=lime]敌方无拼点卡！[%s] 直接命中 %s！[/color]" % [card.card_name, boss_name])
		for d in card.dice_list:
			if d.dice_type == DiceData.DiceType.ATTACK:
				_damage_boss(d.fixed_value + minion_strength)
			elif d.dice_type == DiceData.DiceType.DEFENSE:
				minion_block += d.fixed_value + minion_defense_growth
		_check_battle_end()
		_refresh_ui()
		return

	var enemy_card := boss_slots[boss_slot_pointer]
	var emo_mods := emotion.get_emotion_modifiers()
	var atk_bonus: int = minion_strength + emo_mods["attack_roll_bonus"]
	var all_bonus: int = emo_mods["all_roll_bonus"] + minion_defense_growth

	_log("[color=white]▶ 我方打出 [%s] 拼点 敌方槽位[%d] [%s][/color]" % [
		card.card_name, boss_slot_pointer + 1, enemy_card.card_name
	])

	var res := ClashResolver.resolve_card_clash(
		card, enemy_card,
		atk_bonus, all_bonus,
		boss_strength, 0
	)

	for step in res["steps"]:
		var outcome: String = step["outcome"]
		var idx: int = step["dice_index"] + 1
		if outcome == "skip":
			_log("  骰子#%d：反击 vs 反击 -> 跳过拼点" % idx)
		elif outcome == "tie":
			_log("  骰子#%d：%d vs %d -> 平局抵消" % [idx, step["val_a"], step["val_b"]])
		elif outcome == "a_win":
			emotion.record_clash(true)
			if step["block_to_a"] > 0:
				minion_block += step["block_to_a"]
				minion_defense_growth += 1  # 防御成长流核心被动！
				_hp_remove_boss(step["hp_remove_to_b"])
				_log("  [color=lime]骰子#%d：%d vs %d 我方防御胜！格挡+%d，敌方生命移除-%d（铁壁成长+1）[/color]" % [
					idx, step["val_a"], step["val_b"], step["block_to_a"], step["hp_remove_to_b"]
				])
			else:
				var dmg := int(round(step["damage_to_b"] * emo_mods["damage_dealt_mult"]))
				_damage_boss(dmg)
				_log("  [color=lime]骰子#%d：%d vs %d 我方胜！对 Boss 造成 %d 伤害[/color]" % [
					idx, step["val_a"], step["val_b"], dmg
				])
		else:
			emotion.record_clash(false)
			if step["block_to_b"] > 0:
				boss_block += step["block_to_b"]
				_hp_remove_minion(step["hp_remove_to_a"])
				_log("  [color=salmon]骰子#%d：%d vs %d 敌方防御胜！Boss 格挡+%d，我方生命移除-%d[/color]" % [
					idx, step["val_a"], step["val_b"], step["block_to_b"], step["hp_remove_to_a"]
				])
			else:
				var raw_dmg: int = step["damage_to_a"] + emo_mods["damage_taken_flat"]
				var dmg := maxi(0, int(round(raw_dmg * emo_mods["damage_taken_mult"])))
				_damage_minion(dmg)
				_log("  [color=salmon]骰子#%d：%d vs %d 敌方胜！对我方爪牙造成 %d 伤害[/color]" % [
					idx, step["val_a"], step["val_b"], dmg
				])

	# 推进敌方拼点槽队列（消失左移 / 未消失指针后移）
	var q_res := ClashResolver.advance_slot_queue(boss_slots, boss_slot_pointer, res["b_card_disappear"])
	boss_slot_pointer = q_res["next_pointer"]
	if not res["b_card_disappear"]:
		_log("  [color=yellow]敌方 [%s] 未消失，拼点指针后移至槽位 %d[/color]" % [enemy_card.card_name, boss_slot_pointer + 1])

	_check_battle_end()
	_refresh_ui()


func _resolve_non_clash_card(card: CardData) -> void:
	if card.id == "c_awaken":
		minion_block += 4
		if card.can_trigger_awakening(emotion.level):
			minion_awakened = true
			minion_strength += 2
			minion_defense_growth += 1
			_log("[color=gold]★ 情感 %d 级达标！[%s] 触发觉醒：力量+2、防御成长+1、格挡+4！[/color]" % [emotion.level, card.card_name])
		else:
			_log("[color=white]打出 [%s]（情感未满3级，仅生效基础效果：格挡+4）[/color]" % card.card_name)
	elif card.id == "c_super_awaken":
		minion_block += 6
		if card.can_trigger_awakening(emotion.level):
			minion_super_awakened = true
			minion_strength += 4
			minion_defense_growth += 2
			_log("[color=magenta]★★ 情感 5 级达标！[%s] 触发超觉醒：力量+4、防御成长+2、格挡+6！[/color]" % card.card_name)
		else:
			_log("[color=white]打出 [%s]（情感未满5级，仅生效基础效果：格挡+6）[/color]" % card.card_name)
	elif card.id == "c_revive_guard":
		player_block += 6
		if minion_revive_countdown > 0:
			minion_revive_countdown = maxi(0, minion_revive_countdown - 1)
			_log("[color=cyan]打出阵亡可用卡 [%s]：牌手格挡+6，爪牙复活倒计时 -1！[/color]" % card.card_name)
		else:
			_log("[color=cyan]打出 [%s]：牌手格挡+6[/color]" % card.card_name)


# ================= 敌方回合与单独意图 =================
func _on_end_turn_pressed() -> void:
	if battle_over:
		return

	# 自动保留前 2 张手牌
	var retain: Array[int] = []
	for i in range(mini(2, deck.hand.size())):
		retain.append(i)
	deck.end_turn(retain)

	_log("[color=orange]--- 敌方回合开始 ---[/color]")

	# 1. 从左到右使用所有剩余未拼点卡牌
	for e_card in boss_slots:
		if battle_over:
			break
		if e_card.is_mass_attack:
			_log("[color=red]⚠ Boss 发动全场大招 [%s]！[/color]" % e_card.card_name)
			if minion_revive_countdown == 0:
				var u_res := ClashResolver.resolve_unilateral_attack(e_card.dice_list, minion_strength, boss_strength)
				_log("  %s 以自身力量(%d)硬拼大招，受到 %d 伤害！" % [minion_name, minion_strength, u_res["total_damage"]])
				_damage_minion(u_res["total_damage"])
			# 牌手侧承受余波伤害
			_damage_player(5)
		else:
			if minion_revive_countdown == 0:
				var u_res := ClashResolver.resolve_unilateral_attack(e_card.dice_list, minion_strength, boss_strength)
				_log("  Boss 未拼点卡 [%s] 单方面攻击 %s（力量拼点后受伤 %d）" % [e_card.card_name, minion_name, u_res["total_damage"]])
				_damage_minion(u_res["total_damage"])
			else:
				# 场上无存活爪牙（空槽）直接打牌手
				var raw := 0
				for d in e_card.dice_list:
					if d.dice_type == DiceData.DiceType.ATTACK:
						raw += d.fixed_value + boss_strength
				_log("  空槽受击！Boss [%s] 直接命中牌手造成 %d 伤害！" % [e_card.card_name, raw])
				_damage_player(raw)

	# 2. 召唤小怪攻击
	if mob_alive and not battle_over:
		if minion_revive_countdown == 0:
			var mob_dice: Array[DiceData] = []
			mob_dice.append(_make_dice(DiceData.DiceType.ATTACK, mob_attack_val))
			var u := ClashResolver.resolve_unilateral_attack(mob_dice, minion_strength, 0)
			_log("  召唤小怪 [%s] 发动攻击，%s 力量拼点后受伤 %d" % [mob_name, minion_name, u["total_damage"]])
			_damage_minion(u["total_damage"])
		else:
			_log("  召唤小怪 [%s] 直接攻击牌手造成 %d 伤害" % [mob_name, mob_attack_val])
			_damage_player(mob_attack_val)

	# 3. 执行不可拼点的单独意图
	if boss_current_intent != null and not battle_over:
		_log("  [color=yellow]%s[/color]" % boss_current_intent.get_summary())
		match boss_current_intent.intent_type:
			EnemyIntentData.IntentType.APPLY_STATUS:
				if boss_current_intent.status_id == "burn":
					minion_burn += boss_current_intent.value
			EnemyIntentData.IntentType.BUFF_SELF:
				if boss_current_intent.status_id == "strength":
					boss_strength += boss_current_intent.value
			EnemyIntentData.IntentType.UNILATERAL_ATTACK:
				_damage_player(boss_current_intent.value)

	# 4. 燃烧状态回合末结算
	if minion_burn > 0 and minion_revive_countdown == 0:
		_log("  [color=salmon]%s 燃烧触发，扣除 %d 点生命[/color]" % [minion_name, minion_burn])
		_hp_remove_minion(minion_burn)
		minion_burn = maxi(0, minion_burn - 1)

	_check_battle_end()
	if not battle_over:
		_start_player_turn()
	else:
		_refresh_ui()


# ================= 伤害、锁血转阶段与胜负判定 =================
func _damage_boss(amount: int) -> void:
	if amount <= 0:
		return
	var absorbed := mini(boss_block, amount)
	boss_block -= absorbed
	var remain := amount - absorbed
	_hp_remove_boss(remain)


func _hp_remove_boss(amount: int) -> void:
	if amount <= 0:
		return
	boss_hp = maxi(0, boss_hp - amount)
	_check_boss_phase_transition()


func _check_boss_phase_transition() -> void:
	if boss_phase == 1 and boss_hp <= 40:
		boss_hp = 40  # 一阶段锁血
		boss_phase = 2
		boss_burn = 0
		boss_bleed = 0
		mob_alive = true
		mob_hp = 10
		stage_bg.color = Color(0.24, 0.12, 0.24)
		_log("[color=magenta]★★★ Boss 锁血触发二阶段！清除负面状态 + 召唤[%s] + 舞台切换二阶段光影！★★★[/color]" % mob_name)
	elif boss_phase == 2 and boss_hp <= 20:
		boss_hp = 20  # 二阶段锁血
		boss_phase = 3
		boss_burn = 0
		boss_bleed = 0
		mob_alive = true
		mob_hp = 12
		stage_bg.color = Color(0.32, 0.08, 0.08)
		_log("[color=red]★★★ Boss 锁血触发三阶段终局！舞台破损高潮开启 + 召唤[%s]！★★★[/color]" % mob_name)


func _damage_minion(amount: int) -> void:
	if amount <= 0 or minion_revive_countdown > 0:
		return
	var absorbed := mini(minion_block, amount)
	minion_block -= absorbed
	_hp_remove_minion(amount - absorbed)


func _hp_remove_minion(amount: int) -> void:
	if amount <= 0 or minion_revive_countdown > 0:
		return
	minion_hp = maxi(0, minion_hp - amount)
	if minion_hp <= 0:
		minion_revive_countdown = 2
		_log("[color=red]✖ %s 阵亡！进入 2 回合复活倒计时（期间普通专属牌变为废牌）[/color]" % minion_name)


func _damage_player(amount: int) -> void:
	if amount <= 0:
		return
	var absorbed := mini(player_block, amount)
	player_block -= absorbed
	var remain := amount - absorbed
	player_hp = maxi(0, player_hp - remain)


func _check_battle_end() -> void:
	if boss_hp <= 0:
		battle_over = true
		_log("\n[color=gold]🏆 胜利！你成功击败了三阶段 %s！[/color]" % boss_name)
	elif player_hp <= 0:
		battle_over = true
		_log("\n[color=red]💀 战败！牌手生命归零。点击“重新开战”再试一次。[/color]")


# ================= 初始卡组与 UI 刷新 =================
func _create_starter_deck() -> Array[CardData]:
	var cards: Array[CardData] = []
	for i in range(3):
		cards.append(_make_card("c_iron_def_%d" % i, "铁壁格挡", 1, [
			_make_dice(DiceData.DiceType.DEFENSE, 7),
		], minion_id))
	for i in range(2):
		cards.append(_make_card("c_iron_combo_%d" % i, "盾击连携", 1, [
			_make_dice(DiceData.DiceType.DEFENSE, 6),
			_make_dice(DiceData.DiceType.ATTACK, 6),
		], minion_id))
	cards.append(_make_card("c_counter", "稳固反制", 1, [
		_make_dice(DiceData.DiceType.COUNTER, 7),
	], minion_id))

	var awaken := _make_card("c_awaken", "★铁壁觉醒(3级觉醒)", 1, [], minion_id)
	awaken.needs_clash = false
	awaken.awaken_emotion_level = 3
	cards.append(awaken)

	var super_awaken := _make_card("c_super_awaken", "★★不屈堡垒(5级超觉醒)", 2, [], minion_id)
	super_awaken.needs_clash = false
	super_awaken.awaken_emotion_level = 5
	cards.append(super_awaken)

	var dead_usable := _make_card("c_revive_guard", "残魂护佑(阵亡可用)", 1, [], minion_id)
	dead_usable.needs_clash = false
	dead_usable.usable_when_dead = true
	cards.append(dead_usable)

	return cards


func _refresh_ui() -> void:
	var phase_titles := {
		1: "【单舞台·第一阶段】常态试探（Boss 锁血线：40）",
		2: "【单舞台·第二阶段】觉醒交锋（Boss 锁血线：20）",
		3: "【单舞台·第三阶段】终局高潮（全特效 / 决战）",
	}
	lbl_stage_banner.text = phase_titles.get(boss_phase, "")

	lbl_player_info.text = "【牌手】HP: %d / %d  |  格挡: %d" % [player_hp, player_max_hp, player_block]

	var minion_state := "阵亡(复活倒计时 %d 回合)" % minion_revive_countdown if minion_revive_countdown > 0 else "存活"
	lbl_minion_info.text = "【爪牙：%s】%s\nHP: %d/%d | 格挡: %d | 力量: %d | 防御成长: +%d | 燃烧: %d\n情感等级: Lv.%d（绿 %.0f%% / 红 %.0f%%）| 觉醒:%s 超觉醒:%s" % [
		minion_name, minion_state,
		minion_hp, minion_max_hp, minion_block, minion_strength, minion_defense_growth, minion_burn,
		emotion.level, emotion.get_green_ratio() * 100.0, emotion.get_red_ratio() * 100.0,
		"已激活" if minion_awakened else "未激活",
		"已激活" if minion_super_awakened else "未激活",
	]

	var mob_txt := " | 召唤小怪：%s (HP:%d, 攻:%d)" % [mob_name, mob_hp, mob_attack_val] if mob_alive else ""
	lbl_boss_info.text = "【Boss：%s】阶段 %d/3\nHP: %d/%d | 格挡: %d | 力量: +%d%s" % [
		boss_name, boss_phase, boss_hp, boss_max_hp, boss_block, boss_strength, mob_txt
	]

	var slots_lines := "【Boss 拼点槽队列】\n"
	if boss_slots.is_empty():
		slots_lines += "  （已清空，此时出牌将直接命中！）"
	else:
		for i in range(boss_slots.size()):
			var mark := "▶ " if i == boss_slot_pointer else "   "
			slots_lines += "%s[%d] %s %s\n" % [mark, i + 1, boss_slots[i].card_name, _format_dice(boss_slots[i])]
	lbl_boss_slots.text = slots_lines

	lbl_boss_intent.text = boss_current_intent.get_summary() if boss_current_intent != null else ""
	lbl_energy.text = "当前费用：%d  |  抽牌堆：%d  |  弃牌堆：%d  |  回合：%d" % [
		deck.current_energy, deck.draw_pile.size(), deck.discard_pile.size(), deck.turn_number
	]
	btn_end_turn.disabled = battle_over

	# 重建手牌按钮
	for child in hand_container.get_children():
		child.queue_free()

	var dead_ids: Array[String] = []
	if minion_revive_countdown > 0:
		dead_ids.append(minion_id)

	for i in range(deck.hand.size()):
		var c := deck.hand[i]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(220, 150)
		var check := deck.can_play_card(c, dead_ids)
		btn.disabled = battle_over or (not check["ok"])
		var dice_str := _format_dice(c) if c.needs_clash else "[非拼点/功能]"
		btn.text = "%s\n费用: %d\n%s" % [c.card_name, c.cost, dice_str]
		btn.pressed.connect(_on_card_clicked.bind(i))
		hand_container.add_child(btn)


func _format_dice(card: CardData) -> String:
	var parts: Array[String] = []
	for d in card.dice_list:
		parts.append("%s%d" % [d.get_type_name(), d.fixed_value])
	return "[" + " / ".join(parts) + "]"


func _make_dice(dtype: DiceData.DiceType, val: int) -> DiceData:
	var d := DiceData.new()
	d.dice_type = dtype
	d.fixed_value = val
	return d


func _make_card(cid: String, cname: String, cost: int, dice: Array, owner_id: String = "") -> CardData:
	var c := CardData.new()
	c.id = cid
	c.card_name = cname
	c.cost = cost
	c.owner_minion_id = owner_id
	for d in dice:
		if d is DiceData:
			c.dice_list.append(d)
	return c


func _log(text: String) -> void:
	log_box.append_text(text + "\n")
