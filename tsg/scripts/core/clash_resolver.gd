class_name ClashResolver
extends RefCounted
## 纯逻辑拼点结算器（不依赖 UI，可直接挂在测试场景里跑控制台日志验证）
## 覆盖：攻/防/反全部组合、平局抵消、多骰子按序拼点、消失左移/未消失后移、预加载批次、单方面力量拼点

const ATTACK := DiceData.DiceType.ATTACK
const DEFENSE := DiceData.DiceType.DEFENSE
const COUNTER := DiceData.DiceType.COUNTER


## 1. 单颗骰子拼点结算（核心矩阵）
## 返回字典包含：outcome("a_win"|"b_win"|"tie"|"skip")、伤害、格挡、生命移除、双方是否消失
static func resolve_single_dice(
	dice_a: DiceData,
	dice_b: DiceData,
	bonus_a: int = 0,
	bonus_b: int = 0
) -> Dictionary:
	var result := {
		"outcome": "tie",
		"val_a": dice_a.fixed_value + bonus_a,
		"val_b": dice_b.fixed_value + bonus_b,
		"damage_to_a": 0,
		"damage_to_b": 0,
		"hp_remove_to_a": 0,  ## 生命移除（不享受加成）
		"hp_remove_to_b": 0,
		"block_to_a": 0,
		"block_to_b": 0,
		"a_disappear": true,
		"b_disappear": true,
	}

	var type_a := dice_a.dice_type
	var type_b := dice_b.dice_type

	# 特殊规则：反击 vs 反击 -> 跳过拼点，双方不消失
	if type_a == COUNTER and type_b == COUNTER:
		result["outcome"] = "skip"
		result["a_disappear"] = false
		result["b_disappear"] = false
		return result

	var val_a: int = result["val_a"]
	var val_b: int = result["val_b"]

	# 平局规则：双方抵消，无伤害无格挡，双方消耗消失
	if val_a == val_b:
		result["outcome"] = "tie"
		return result

	var diff: int = abs(val_a - val_b)
	var a_wins: bool = val_a > val_b
	result["outcome"] = "a_win" if a_wins else "b_win"

	var win_type: DiceData.DiceType = type_a if a_wins else type_b
	var lose_type: DiceData.DiceType = type_b if a_wins else type_a

	# 根据胜方与败方的骰子类型分流结算
	match win_type:
		ATTACK:
			# 进攻胜（对进攻/防御/反击）：对败方造成超出点数伤害，双方消失
			if a_wins:
				result["damage_to_b"] = diff
			else:
				result["damage_to_a"] = diff

		DEFENSE:
			# 防御胜（对进攻/防御/反击）：获得超出点数格挡 + 对败方造成超出点数一半生命移除，双方消失
			var hp_remove := int(floor(diff * 0.5))
			if a_wins:
				result["block_to_a"] = diff
				result["hp_remove_to_b"] = hp_remove
			else:
				result["block_to_b"] = diff
				result["hp_remove_to_a"] = hp_remove

		COUNTER:
			# 反击胜：对败方造成超出点数伤害
			if a_wins:
				result["damage_to_b"] = diff
				# 仅在“进攻 vs 反击”且反击胜时，反击保留不消失；防御 vs 反击结算后消失
				if lose_type == ATTACK:
					result["a_disappear"] = false
			else:
				result["damage_to_a"] = diff
				if lose_type == ATTACK:
					result["b_disappear"] = false

	return result


## 2. 整张多骰子卡牌对拼（按顺序逐颗拼点）
## 若一方骰子数多于另一方，多出的骰子按单方面行动记录在 extra_unopposed 中
static func resolve_card_clash(
	card_a: CardData,
	card_b: CardData,
	bonus_a_attack: int = 0,
	bonus_a_all: int = 0,
	bonus_b_attack: int = 0,
	bonus_b_all: int = 0
) -> Dictionary:
	var steps: Array[Dictionary] = []
	var count_a := card_a.dice_list.size()
	var count_b := card_b.dice_list.size()
	var pair_count := mini(count_a, count_b)

	var a_keep_card := false
	var b_keep_card := false

	for i in range(pair_count):
		var d_a := card_a.dice_list[i]
		var d_b := card_b.dice_list[i]
		var b_a := bonus_a_all + (bonus_a_attack if d_a.dice_type == ATTACK else 0)
		var b_b := bonus_b_all + (bonus_b_attack if d_b.dice_type == ATTACK else 0)

		var step := resolve_single_dice(d_a, d_b, b_a, b_b)
		step["dice_index"] = i
		steps.append(step)

		if not step["a_disappear"]:
			a_keep_card = true
		if not step["b_disappear"]:
			b_keep_card = true

	# 记录多出骰子的单方面结算（例如 A 有 3 颗骰子，B 只有 2 颗）
	var unopposed: Array[Dictionary] = []
	if count_a > pair_count:
		for i in range(pair_count, count_a):
			var d_a := card_a.dice_list[i]
			var b_a := bonus_a_all + (bonus_a_attack if d_a.dice_type == ATTACK else 0)
			unopposed.append({"side": "a", "dice": d_a, "final_value": d_a.fixed_value + b_a})
	elif count_b > pair_count:
		for i in range(pair_count, count_b):
			var d_b := card_b.dice_list[i]
			var b_b := bonus_b_all + (bonus_b_attack if d_b.dice_type == ATTACK else 0)
			unopposed.append({"side": "b", "dice": d_b, "final_value": d_b.fixed_value + b_b})

	return {
		"steps": steps,
		"unopposed": unopposed,
		"a_card_disappear": not a_keep_card,
		"b_card_disappear": not b_keep_card,
	}


## 3. 单方面受击（被攻击时用自身力量与对面拼点一次，多段伤害仅第一次拼点）
static func resolve_unilateral_attack(
	enemy_dice_list: Array[DiceData],
	defender_strength: int,
	enemy_attack_bonus: int = 0
) -> Dictionary:
	var total_damage := 0
	var first_clashed := false
	var logs: Array[Dictionary] = []

	for i in range(enemy_dice_list.size()):
		var d := enemy_dice_list[i]
		if d.dice_type != ATTACK:
			continue

		var atk_val := d.fixed_value + enemy_attack_bonus
		if not first_clashed:
			first_clashed = true
			var diff := maxi(0, atk_val - defender_strength)
			total_damage += diff
			logs.append({
				"hit_index": i,
				"clashed_with_strength": true,
				"enemy_val": atk_val,
				"defender_strength": defender_strength,
				"damage": diff,
			})
		else:
			total_damage += atk_val
			logs.append({
				"hit_index": i,
				"clashed_with_strength": false,
				"enemy_val": atk_val,
				"damage": atk_val,
			})

	return {
		"total_damage": total_damage,
		"logs": logs,
	}


## 4. 拼点槽位移与预加载队列推进器
## - 卡牌消失：移出当前格，后续卡牌自动左移一格，指针保持指向当前格（新第 1 槽）
## - 卡牌未消失：保留在原位，指针向后移一格
## - 若指针走完当前预加载批次，返回 need_reload_batch = true，通知外部重新加载后续卡牌
static func advance_slot_queue(
	preloaded_slots: Array,
	current_pointer: int,
	card_disappeared: bool
) -> Dictionary:
	var next_pointer := current_pointer

	if card_disappeared:
		if current_pointer >= 0 and current_pointer < preloaded_slots.size():
			preloaded_slots.remove_at(current_pointer)
		# 左移后，指针不变（自然指向原本右侧补上来的新卡）
	else:
		# 卡牌未消失，指针向后移一格
		next_pointer += 1

	var need_reload := next_pointer >= preloaded_slots.size()
	if need_reload:
		next_pointer = 0

	return {
		"slots": preloaded_slots,
		"next_pointer": next_pointer,
		"need_reload_batch": need_reload,
	}
