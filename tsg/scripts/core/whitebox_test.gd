extends Node
## 白盒控制台测试脚本
## 使用方法：
## 1. 在 Godot 4 中新建一个 2D 场景（或普通 Node 场景）
## 2. 将本脚本挂载到根节点上
## 3. 按 F6（运行当前场景），在底部“输出”面板即可看到完整结算日志


func _ready() -> void:
	print("==================================================")
	print("   肉鸽拼点卡牌 Demo - 核心逻辑白盒测试开始")
	print("==================================================")
	_test_multi_dice_clash_and_slot_shift()
	_test_unilateral_strength_clash()
	_test_emotion_and_awakening()
	_test_deck_and_dead_minion_cards()
	_test_enemy_unilateral_intent()
	print("==================================================")
	print("   全部白盒测试执行完毕！")
	print("==================================================")


func _make_dice(dtype: DiceData.DiceType, val: int) -> DiceData:
	var d := DiceData.new()
	d.dice_type = dtype
	d.fixed_value = val
	return d


func _make_card(cid: String, cname: String, cost: int, dice: Array[DiceData], owner_id: String = "") -> CardData:
	var c := CardData.new()
	c.id = cid
	c.card_name = cname
	c.cost = cost
	c.owner_minion_id = owner_id
	c.dice_list = dice
	return c


func _test_multi_dice_clash_and_slot_shift() -> void:
	print("\n--- [测试 1] 多骰子拼点矩阵 + 槽位左移/后移与预加载 ---")
	# 我方卡：[防御 8, 进攻 5]
	var player_card := _make_card("p1", "铁壁反震", 1, [
		_make_dice(DiceData.DiceType.DEFENSE, 8),
		_make_dice(DiceData.DiceType.ATTACK, 5),
	])
	# 敌方卡：[进攻 4, 反击 7]
	var enemy_card := _make_card("e1", "狂袭反制", 1, [
		_make_dice(DiceData.DiceType.ATTACK, 4),
		_make_dice(DiceData.DiceType.COUNTER, 7),
	])

	var res := ClashResolver.resolve_card_clash(player_card, enemy_card)
	for step in res["steps"]:
		print("第 %d 颗骰子：%d vs %d -> 结果=%s | 我方格挡+%d 敌方生命移除-%d | 我方受伤=%d" % [
			step["dice_index"] + 1,
			step["val_a"],
			step["val_b"],
			step["outcome"],
			step["block_to_a"],
			step["hp_remove_to_b"],
			step["damage_to_a"],
		])
	print("卡牌去向：我方消失=%s，敌方消失=%s（因敌方反击赢了进攻，敌方反击卡保留！）" % [
		str(res["a_card_disappear"]),
		str(res["b_card_disappear"]),
	])

	# 测试预加载队列与指针推进
	var preload_slots: Array = [enemy_card, _make_card("e2", "后续打击", 1, [_make_dice(DiceData.DiceType.ATTACK, 6)])]
	var q1 := ClashResolver.advance_slot_queue(preload_slots, 0, res["b_card_disappear"])
	print("敌方未消失 -> 指针后移至索引 %d，需要重新加载下一批=%s" % [q1["next_pointer"], str(q1["need_reload_batch"])])

	var q2 := ClashResolver.advance_slot_queue(q1["slots"], q1["next_pointer"], true)
	print("下一槽拼完消失 -> 剩余槽数 %d，需要重新加载下一批=%s" % [q2["slots"].size(), str(q2["need_reload_batch"])])


func _test_unilateral_strength_clash() -> void:
	print("\n--- [测试 2] 单方面受击（多段伤害仅第一次用自身力量拼点） ---")
	var multi_hit: Array[DiceData] = [
		_make_dice(DiceData.DiceType.ATTACK, 7),
		_make_dice(DiceData.DiceType.ATTACK, 4),
	]
	var res := ClashResolver.resolve_unilateral_attack(multi_hit, 5)
	print("敌方两段攻击 [7, 4] 打击力量为 5 的爪牙 -> 总伤害 = %d（第1段 7-5=2，第2段直接吃 4）" % res["total_damage"])


func _test_emotion_and_awakening() -> void:
	print("\n--- [测试 3] 情感 1->3 级红绿值 + 觉醒卡不限等级打出 ---")
	var emo := EmotionManager.new()
	var awaken_card := CardData.new()
	awaken_card.card_name = "铁壁觉醒"
	awaken_card.needs_clash = false
	awaken_card.awaken_emotion_level = 3

	print("情感 %d 级打出觉醒卡 -> 触发觉醒=%s（未达标仅生效基础效果）" % [emo.level, str(awaken_card.can_trigger_awakening(emo.level))])

	# 连续拼赢 8 次：1->2(3次)，2->3(5次)，绿值 100% > 60%
	for _i in range(8):
		emo.record_clash(true)

	var mods := emo.get_emotion_modifiers()
	print("拼赢 8 次后：情感等级=%d，拼点槽=%d，绿值占比=%.0f%%，受伤增减=%d，额外抽牌=+%d" % [
		emo.level,
		emo.get_slot_count(),
		emo.get_green_ratio() * 100.0,
		mods["damage_taken_flat"],
		emo.get_extra_draw(),
	])
	print("情感 %d 级打出觉醒卡 -> 触发觉醒=%s" % [emo.level, str(awaken_card.can_trigger_awakening(emo.level))])


func _test_deck_and_dead_minion_cards() -> void:
	print("\n--- [测试 4] 抽牌/留牌2张/每回合限洗1次 + 阵亡爪牙废牌 ---")
	var deck := DeckManager.new()
	var sample_cards: Array[CardData] = []
	for i in range(6):
		var c := _make_card("c_%d" % i, "护盾卡#%d" % (i + 1), 1, [_make_dice(DiceData.DiceType.DEFENSE, 5)], "minion_a")
		if i == 5:
			c.card_name = "残魂守护(阵亡可用)"
			c.usable_when_dead = true
		sample_cards.append(c)

	deck.setup_battle_deck(sample_cards)
	deck.start_turn(0, 0)
	print("第 1 回合开始：抽到 %d 张，当前费用 %d" % [deck.hand.size(), deck.current_energy])

	# 测试阵亡废牌判定
	var dead_list: Array[String] = ["minion_a"]
	var normal_check := deck.can_play_card(sample_cards[0], dead_list)
	var special_check := deck.can_play_card(sample_cards[5], dead_list)
	print("爪牙 A 阵亡时：普通专属卡可用=%s（%s）；阵亡可用特定卡=%s" % [
		str(normal_check["ok"]),
		normal_check["reason"],
		str(special_check["ok"]),
	])

	# 回合结束保留前 2 张，进入第 2 回合（含 1 名 3 级情感爪牙多抽 1 张）
	deck.end_turn([0, 1])
	print("第 1 回合结束保留后手牌数=%d，弃牌堆=%d" % [deck.hand.size(), deck.discard_pile.size()])
	deck.start_turn(1, 0)
	print("第 2 回合开始（1名3级爪牙）：手牌数=%d，本回合是否触发洗牌=%s" % [deck.hand.size(), str(deck.reshuffled_this_turn)])


func _test_enemy_unilateral_intent() -> void:
	print("\n--- [测试 5] 怪物单独意图（不可拼点，敌方回合发动） ---")
	var intent := EnemyIntentData.new()
	intent.intent_name = "深渊灼烧"
	intent.intent_type = EnemyIntentData.IntentType.APPLY_STATUS
	intent.status_id = "burn"
	intent.value = 3
	print(intent.get_summary())
