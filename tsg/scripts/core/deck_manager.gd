class_name DeckManager
extends RefCounted
## 抽牌堆、手牌、弃牌堆与费用管理器
## 规则：第1回合抽4张，之后每回合抽2张(+每名3级情感爪牙1张)；
##       每回合最多洗牌1次；手牌上限10张；回合结束最多保留2张；
##       基础费用3点(+每名5级情感爪牙1点)

const MAX_HAND_SIZE: int = 10
const MAX_RETAIN_COUNT: int = 2
const FIRST_TURN_DRAW: int = 4
const NORMAL_TURN_DRAW: int = 2
const BASE_ENERGY: int = 3

var draw_pile: Array[CardData] = []
var hand: Array[CardData] = []
var discard_pile: Array[CardData] = []

var turn_number: int = 0
var current_energy: int = 0
var reshuffled_this_turn: bool = false


## 开战初始化：复制卡组到抽牌堆并洗牌
func setup_battle_deck(full_deck: Array[CardData]) -> void:
	draw_pile.clear()
	hand.clear()
	discard_pile.clear()
	turn_number = 0
	reshuffled_this_turn = false

	for card in full_deck:
		draw_pile.append(card)
	draw_pile.shuffle()


## 回合开始：恢复费用、重置本回合洗牌次数、按情感等级抽牌
func start_turn(emotion3_minion_count: int = 0, emotion5_minion_count: int = 0) -> Array[CardData]:
	turn_number += 1
	reshuffled_this_turn = false
	current_energy = BASE_ENERGY + emotion5_minion_count

	var draw_count := FIRST_TURN_DRAW if turn_number == 1 else (NORMAL_TURN_DRAW + emotion3_minion_count)
	return draw_cards(draw_count)


## 抽牌（遵守手牌上限 10 张与每回合最多洗牌 1 次）
func draw_cards(count: int) -> Array[CardData]:
	var drawn: Array[CardData] = []

	for _i in range(count):
		if hand.size() >= MAX_HAND_SIZE:
			break

		if draw_pile.is_empty():
			# 抽牌堆空了：若弃牌堆有牌且本回合还没洗过牌，则洗入抽牌堆
			if not discard_pile.is_empty() and not reshuffled_this_turn:
				_reshuffle_discard_into_draw()
			else:
				break

		if draw_pile.is_empty():
			break

		var card: CardData = draw_pile.pop_back()
		hand.append(card)
		drawn.append(card)

	return drawn


func _reshuffle_discard_into_draw() -> void:
	for card in discard_pile:
		draw_pile.append(card)
	discard_pile.clear()
	draw_pile.shuffle()
	reshuffled_this_turn = true


## 判断手牌当前是否可打出（检查费用与爪牙阵亡废牌规则）
func can_play_card(card: CardData, dead_minion_ids: Array[String]) -> Dictionary:
	if card.cost > current_energy:
		return {"ok": false, "reason": "费用不足（需要 %d，当前 %d）" % [card.cost, current_energy]}

	if card.owner_minion_id != "" and card.owner_minion_id in dead_minion_ids:
		if not card.usable_when_dead:
			return {"ok": false, "reason": "所属爪牙已阵亡，该牌当前为废牌"}

	return {"ok": true, "reason": ""}


## 从手牌打出一张牌（扣费并移入弃牌堆）
func play_card_from_hand(hand_index: int, dead_minion_ids: Array[String] = []) -> Dictionary:
	if hand_index < 0 or hand_index >= hand.size():
		return {"ok": false, "reason": "手牌索引无效"}

	var card := hand[hand_index]
	var check := can_play_card(card, dead_minion_ids)
	if not check["ok"]:
		return check

	current_energy -= card.cost
	hand.remove_at(hand_index)
	discard_pile.append(card)
	return {"ok": true, "card": card}


## 回合结束：保留最多 2 张指定索引的手牌，其余全部弃置
func end_turn(retain_indices: Array[int] = []) -> void:
	var kept: Array[CardData] = []
	var retain_used := 0

	for i in range(hand.size()):
		var card := hand[i]
		if i in retain_indices and retain_used < MAX_RETAIN_COUNT:
			kept.append(card)
			retain_used += 1
		else:
			discard_pile.append(card)

	hand = kept
