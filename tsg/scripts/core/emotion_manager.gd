class_name EmotionManager
extends RefCounted
## 情感等级与红绿值管理器（1-5 级，拼赢计绿值、拼输计红值）

signal emotion_leveled_up(new_level: int, total_gained_levels: int)

## 升级所需拼点次数：1->2(3), 2->3(5), 3->4(7), 4->5(7)
const UPGRADE_THRESHOLDS: Dictionary = {
	1: 3,
	2: 5,
	3: 7,
	4: 7,
}

var level: int = 1
var current_stage_clashes: int = 0
var green_points: int = 0  ## 拼赢次数
var red_points: int = 0    ## 拼输次数
var total_levels_gained_in_battle: int = 0  ## 本战累计提升级数（战后计入专属装备定制进度）


## 记录一次拼点结果（平局抵消时不要调用本函数）
func record_clash(is_win: bool) -> void:
	if is_win:
		green_points += 1
	else:
		red_points += 1

	if level >= 5:
		return

	current_stage_clashes += 1
	var needed: int = UPGRADE_THRESHOLDS.get(level, 999)
	if current_stage_clashes >= needed:
		current_stage_clashes -= needed
		level += 1
		total_levels_gained_in_battle += 1
		emotion_leveled_up.emit(level, total_levels_gained_in_battle)


## 返回当前拼点槽数量：1级=1槽，3级=2槽，5级=3槽
func get_slot_count() -> int:
	if level >= 5:
		return 3
	if level >= 3:
		return 2
	return 1


## 计算红值比例（0.0 ~ 1.0）
func get_red_ratio() -> float:
	var total := red_points + green_points
	if total == 0:
		return 0.5
	return float(red_points) / float(total)


## 计算绿值比例（0.0 ~ 1.0）
func get_green_ratio() -> float:
	var total := red_points + green_points
	if total == 0:
		return 0.5
	return float(green_points) / float(total)


## 获取当前情感加成（红/绿 > 60% 生效；40%-60% 平衡区间无额外效果）
func get_emotion_modifiers() -> Dictionary:
	var mods := {
		"attack_roll_bonus": 0,      ## 进攻骰子点数加成
		"all_roll_bonus": 0,         ## 所有拼点点数加成
		"damage_taken_flat": 0,      ## 受到伤害固定增减
		"damage_dealt_mult": 1.0,    ## 造成伤害倍率
		"damage_taken_mult": 1.0,    ## 受到伤害倍率
	}

	var red_dominant := get_red_ratio() > 0.6
	var green_dominant := get_green_ratio() > 0.6

	# 3 级效果
	if level >= 3:
		if red_dominant:
			mods["attack_roll_bonus"] += 1
			mods["damage_taken_flat"] += 2
		elif green_dominant:
			mods["damage_taken_flat"] -= 1

	# 5 级效果
	if level >= 5:
		if red_dominant:
			mods["damage_dealt_mult"] *= 2.0
			mods["damage_taken_mult"] *= 2.0
		elif green_dominant:
			mods["all_roll_bonus"] += 2

	return mods


## 3 级爪牙提供额外抽牌 +1
func get_extra_draw() -> int:
	return 1 if level >= 3 else 0


## 5 级爪牙提供额外费用 +1
func get_extra_energy() -> int:
	return 1 if level >= 5 else 0
