class_name RunState
extends RefCounted
## 单局肉鸽全局状态：牌手血量、金币、3名防御流爪牙、卡组、装备、遗物与 16 节点多路地图

# 专属装备定制门槛（正式版 40 点；Demo 在 16 节点内建议先用 12 点测试，可随时改为 40）
const EXCLUSIVE_GEAR_THRESHOLD: int = 12
const BOOSTER_PACK_PRICE: int = 30
const CUSTOM_EXCLUSIVE_PRICE: int = 250

var player_hp: int = 30
var player_max_hp: int = 30
var gold: int = 60

## 爪牙字典：minion_id -> Dictionary（含血量、力量、累计情感点、装备列表、专属装备标记）
var minions: Dictionary = {}
const MIN_CARDS_PER_MINION: int = 4

## 当前出战卡组（战斗时实际带入抽牌堆；每名上场爪牙至少需编入 4 张专属卡）
var master_deck: Array[CardData] = []
## 卡牌背包（战后掉落与商店买包获得的卡牌统一放入背包，可在卡组编辑器中自由编入/移出）
var card_inventory: Array[CardData] = []
## 最近一次操作提示（如战后入包、商店买包提示）
var last_notice: String = ""
## 已拥有遗物名称列表
var relics: Array[String] = []
## 16 节点多路地图数据（使用通用 Array 避免 Godot 4.5 严格数组字面量赋值报错）
var map_nodes: Array = []
## 已触发过的事件节点 ID（多个战斗节点连到同一事件时，仅可激活一次）
var triggered_events: Array[String] = []
## 已在哪些商店定制过专属装备（每商店限 1 次）
var shop_custom_used_nodes: Array[String] = []


func _init() -> void:
	_init_minions()
	_init_16_node_map()


func _init_minions() -> void:
	minions = {
		"minion_ironwall": {
			"id": "minion_ironwall",
			"name": "铁壁卫士",
			"role": "防御成长核心（防赢永久+1防御点数）",
			"max_hp": 18,
			"base_strength": 3,
			"emotion_total_points": 0,
			"equipments": [],
			"has_exclusive": false,
			"exclusive_name": "不朽壁垒徽记（防御骰子基础+2）",
		},
		"minion_counter": {
			"id": "minion_counter",
			"name": "反制护卫",
			"role": "防反连携（擅长反击保留与清理多段进攻）",
			"max_hp": 16,
			"base_strength": 4,
			"emotion_total_points": 0,
			"equipments": [],
			"has_exclusive": false,
			"exclusive_name": "镜反刃甲（反击骰子基础+2）",
		},
		"minion_support": {
			"id": "minion_support",
			"name": "共鸣辅助",
			"role": "绿情绪与护盾支援（含阵亡可用应急牌）",
			"max_hp": 15,
			"base_strength": 2,
			"emotion_total_points": 0,
			"equipments": [],
			"has_exclusive": false,
			"exclusive_name": "静谧回响铃（每回合开始牌手格挡+3）",
		},
	}


## 构建 16 节点《废墟图书馆》式多路交错地图（复用小怪组合，测成长与经济真实曲线）
func _init_16_node_map() -> void:
	map_nodes.clear()
	# 深度 0：起点
	map_nodes.append({"id": "n0", "depth": 0, "name": "入口据点", "type": "npc", "unlocked": true, "cleared": true, "npc": "向导·诺亚：欢迎来到演武回廊。", "next": ["n1", "n2"]})
	# 深度 1：双路普通战（复用小怪）
	map_nodes.append({"id": "n1", "depth": 1, "name": "回廊哨兵 A", "type": "combat", "enemy_tier": "mob_a", "unlocked": false, "cleared": false, "npc": "战后哨兵残影：北侧藏有补给。", "next": ["n3", "n4"]})
	map_nodes.append({"id": "n2", "depth": 1, "name": "回廊哨兵 B", "type": "combat", "enemy_tier": "mob_b", "unlocked": false, "cleared": false, "npc": "流浪铁匠：记得把用不上的牌卖掉换装备。", "next": ["n4", "n5"]})
	# 深度 2：事件交错（n4 同时被 n1 和 n2 连接，测试仅触发一次！）
	map_nodes.append({"id": "n3", "depth": 2, "name": "事件·残破祭坛", "type": "event", "unlocked": false, "cleared": false, "npc": "祭坛守卫：已献祭完毕。", "next": ["n6"]})
	map_nodes.append({"id": "n4", "depth": 2, "name": "事件·迷雾旅人(共享)", "type": "event", "unlocked": false, "cleared": false, "npc": "迷雾旅人：我们之前已经交易过了。", "next": ["n6", "n7"]})
	map_nodes.append({"id": "n5", "depth": 2, "name": "商店·前哨黑市", "type": "shop", "unlocked": false, "cleared": false, "npc": "黑市商人：随时欢迎回头买卖。", "next": ["n7"]})
	# 深度 3：普通战填充成长曲线
	map_nodes.append({"id": "n6", "depth": 3, "name": "巡逻卫队(双怪)", "type": "combat", "enemy_tier": "mob_c", "unlocked": false, "cleared": false, "npc": "倒下的旗手：前方有精英守门。", "next": ["n8", "n9"]})
	map_nodes.append({"id": "n7", "depth": 3, "name": "灼热猎犬群", "type": "combat", "enemy_tier": "mob_b", "unlocked": false, "cleared": false, "npc": "猎犬驯兽师：火焰会考验你的格挡。", "next": ["n9", "n10"]})
	# 深度 4：精英 + 事件 + 普通战
	map_nodes.append({"id": "n8", "depth": 4, "name": "精英·赤红执刑官", "type": "elite", "enemy_tier": "elite_1", "unlocked": false, "cleared": false, "npc": "执刑官残响：你的盾很硬。", "next": ["n11"]})
	map_nodes.append({"id": "n9", "depth": 4, "name": "事件·旧日书架", "type": "event", "unlocked": false, "cleared": false, "npc": "司书投影：知识已归你所有。", "next": ["n11", "n12"]})
	map_nodes.append({"id": "n10", "depth": 4, "name": "重甲巡卫", "type": "combat", "enemy_tier": "mob_a", "unlocked": false, "cleared": false, "npc": "巡卫队长：商店就在前面。", "next": ["n12"]})
	# 深度 5：战前休整商店 + 普通战
	map_nodes.append({"id": "n11", "depth": 5, "name": "商店·深渊工坊", "type": "shop", "unlocked": false, "cleared": false, "npc": "工坊大师：情感攒够了就来定制专属装备。", "next": ["n13", "n14"]})
	map_nodes.append({"id": "n12", "depth": 5, "name": "深渊先锋", "type": "combat", "enemy_tier": "mob_c", "unlocked": false, "cleared": false, "npc": "先锋残影：Boss 就在终点。", "next": ["n14"]})
	# 深度 6：终局前精英与最后普通战
	map_nodes.append({"id": "n13", "depth": 6, "name": "精英·镜面审判者", "type": "elite", "enemy_tier": "elite_2", "unlocked": false, "cleared": false, "npc": "审判者：你已准备好面对演武者。", "next": ["n15"]})
	map_nodes.append({"id": "n14", "depth": 6, "name": "深渊守门人", "type": "combat", "enemy_tier": "mob_b", "unlocked": false, "cleared": false, "npc": "守门人：大门已为你敞开。", "next": ["n15"]})
	# 深度 7：三阶段 Boss
	map_nodes.append({"id": "n15", "depth": 7, "name": "★BOSS·深渊演武者", "type": "boss", "enemy_tier": "boss", "unlocked": false, "cleared": false, "npc": "演武者：精彩的演出！", "next": []})


## 统计某名爪牙当前在【出战卡组】中的专属卡牌数量（必须 >= 4 张才处于激活可出战状态）
func get_minion_card_count(minion_id: String) -> int:
	var count := 0
	for c in master_deck:
		if c.owner_minion_id == minion_id:
			count += 1
	return count


## 统计某名爪牙当前在【背包】中的专属卡牌数量
func get_inventory_minion_card_count(minion_id: String) -> int:
	var count := 0
	for c in card_inventory:
		if c.owner_minion_id == minion_id:
			count += 1
	return count


## 获取所有已激活（出战卡组中专属卡数 >= 4）的出战爪牙 ID 列表
func get_active_minion_ids() -> Array[String]:
	var active: Array[String] = []
	for mid in minions.keys():
		if get_minion_card_count(mid) >= MIN_CARDS_PER_MINION:
			active.append(mid)
	return active


## 获得新卡牌统一放入背包
func add_card_to_inventory(card: CardData) -> void:
	card_inventory.append(card)


## 从背包移入出战卡组
func move_card_to_deck(card: CardData) -> bool:
	var idx := card_inventory.find(card)
	if idx == -1:
		return false
	card_inventory.remove_at(idx)
	master_deck.append(card)
	return true


## 从出战卡组移回背包
func move_card_to_inventory(card: CardData) -> bool:
	var idx := master_deck.find(card)
	if idx == -1:
		return false
	master_deck.remove_at(idx)
	card_inventory.append(card)
	return true


## 将所有在出战卡组中不足 4 张的爪牙专属卡一键退回背包
func recall_incomplete_minions_to_inventory() -> int:
	var moved := 0
	for mid in minions.keys():
		var cnt := get_minion_card_count(mid)
		if cnt > 0 and cnt < MIN_CARDS_PER_MINION:
			for i in range(master_deck.size() - 1, -1, -1):
				if master_deck[i].owner_minion_id == mid:
					var c := master_deck[i]
					master_deck.remove_at(i)
					card_inventory.append(c)
					moved += 1
	return moved


## 校验当前出战卡组合法性：
## 1. 至少有 1 名爪牙在出战卡组中拥有 >= 4 张专属卡
## 2. 任意爪牙在出战卡组中的专属卡数只能为 0（不上场）或 >= 4（达标上场），不能停留在 1~3 张
func validate_deck() -> Dictionary:
	var active: Array[String] = []
	var incomplete: Array[String] = []
	for mid in minions.keys():
		var cnt := get_minion_card_count(mid)
		if cnt >= MIN_CARDS_PER_MINION:
			active.append(mid)
		elif cnt > 0:
			incomplete.append(minions[mid]["name"] + "(%d/%d)" % [cnt, MIN_CARDS_PER_MINION])

	if active.is_empty():
		return {
			"ok": false,
			"reason": "至少需要 1 名爪牙编入 ≥%d 张专属卡才能出战！" % MIN_CARDS_PER_MINION,
			"incomplete": incomplete,
			"active": active,
		}
	if not incomplete.is_empty():
		return {
			"ok": false,
			"reason": "以下爪牙上场卡不足 %d 张，请补齐或撤回背包：%s" % [MIN_CARDS_PER_MINION, "、".join(incomplete)],
			"incomplete": incomplete,
			"active": active,
		}
	return {
		"ok": true,
		"reason": "",
		"incomplete": incomplete,
		"active": active,
	}


## 判断出战卡组中的某张卡是否允许直接出售（不能破坏最后一名激活爪牙的 4 张下限，也不能把已上场爪牙卖成不足 4 张）
func can_sell_deck_card(card: CardData) -> bool:
	if not card.can_sell:
		return false
	if card.owner_minion_id == "":
		return true
	var cnt := get_minion_card_count(card.owner_minion_id)
	return cnt > MIN_CARDS_PER_MINION


## 判断节点当前是否可进入（规则：任意已解锁节点的相邻节点均可跳转）
func is_node_reachable(node_id: String) -> bool:
	for n in map_nodes:
		if n["unlocked"] and node_id in n["next"]:
			return true
	return false


func get_node_by_id(node_id: String) -> Dictionary:
	for n in map_nodes:
		if n["id"] == node_id:
			return n
	return {}


## 卡池工厂：生成指定爪牙或通用/敌方卡牌
static func create_card_from_pool(minion_id: String, variant_idx: int) -> CardData:
	var c := CardData.new()
	c.owner_minion_id = minion_id
	c.base_price = 20

	if minion_id == "minion_ironwall":
		match variant_idx % 4:
			0:
				c.id = "iw_def"
				c.card_name = "铁壁格挡"
				c.cost = 1
				c.dice_list.append(_dice(DiceData.DiceType.DEFENSE, 7))
			1:
				c.id = "iw_combo"
				c.card_name = "盾击连携"
				c.cost = 1
				c.dice_list.append(_dice(DiceData.DiceType.DEFENSE, 6))
				c.dice_list.append(_dice(DiceData.DiceType.ATTACK, 6))
			2:
				c.id = "iw_awaken"
				c.card_name = "★铁壁觉醒(3级)"
				c.cost = 1
				c.rarity = CardData.Rarity.RARE
				c.base_price = 40
				c.needs_clash = false
				c.awaken_emotion_level = 3
			3:
				c.id = "iw_super"
				c.card_name = "★★不屈堡垒(5级)"
				c.cost = 2
				c.rarity = CardData.Rarity.EPIC
				c.base_price = 60
				c.needs_clash = false
				c.awaken_emotion_level = 5
	elif minion_id == "minion_counter":
		match variant_idx % 4:
			0:
				c.id = "ct_guard"
				c.card_name = "镜面反制"
				c.cost = 1
				c.dice_list.append(_dice(DiceData.DiceType.COUNTER, 7))
			1:
				c.id = "ct_twin"
				c.card_name = "防反二连"
				c.cost = 1
				c.dice_list.append(_dice(DiceData.DiceType.DEFENSE, 5))
				c.dice_list.append(_dice(DiceData.DiceType.COUNTER, 7))
			2:
				c.id = "ct_awaken"
				c.card_name = "★镜刃觉醒(3级)"
				c.cost = 1
				c.rarity = CardData.Rarity.RARE
				c.base_price = 40
				c.needs_clash = false
				c.awaken_emotion_level = 3
			3:
				c.id = "ct_super"
				c.card_name = "★★绝反领域(5级)"
				c.cost = 2
				c.rarity = CardData.Rarity.EPIC
				c.base_price = 60
				c.needs_clash = false
				c.awaken_emotion_level = 5
	elif minion_id == "minion_support":
		match variant_idx % 4:
			0:
				c.id = "sp_shield"
				c.card_name = "共鸣护盾"
				c.cost = 1
				c.dice_list.append(_dice(DiceData.DiceType.DEFENSE, 6))
				c.dice_list.append(_dice(DiceData.DiceType.DEFENSE, 4))
			1:
				c.id = "sp_dead"
				c.card_name = "残魂护佑(阵亡可用)"
				c.cost = 1
				c.needs_clash = false
				c.usable_when_dead = true
			2:
				c.id = "sp_awaken"
				c.card_name = "★共鸣觉醒(3级)"
				c.cost = 1
				c.rarity = CardData.Rarity.RARE
				c.base_price = 40
				c.needs_clash = false
				c.awaken_emotion_level = 3
			3:
				c.id = "sp_super"
				c.card_name = "★★圣域回响(5级)"
				c.cost = 2
				c.rarity = CardData.Rarity.EPIC
				c.base_price = 60
				c.needs_clash = false
				c.awaken_emotion_level = 5
	else:
		# 敌方/通用掉落卡（卖价略高，用于构筑补充或卖卡变现）
		c.owner_minion_id = ""
		c.base_price = 30
		if variant_idx % 2 == 0:
			c.id = "en_slash"
			c.card_name = "缴获·重斩"
			c.cost = 1
			c.dice_list.append(_dice(DiceData.DiceType.ATTACK, 8))
		else:
			c.id = "en_aegis"
			c.card_name = "缴获·暗盾"
			c.cost = 1
			c.dice_list.append(_dice(DiceData.DiceType.DEFENSE, 8))

	return c


static func _dice(dtype: DiceData.DiceType, val: int) -> DiceData:
	var d := DiceData.new()
	d.dice_type = dtype
	d.fixed_value = val
	return d
