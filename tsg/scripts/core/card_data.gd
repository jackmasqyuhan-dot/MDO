class_name CardData
extends Resource
## 单张卡牌的通用数据模板（在 Godot 编辑器里新建 .tres 资源即可配卡，无需改代码）

enum Rarity {
	COMMON,     ## 普通
	RARE,       ## 稀有
	EPIC,       ## 史诗
	SPECIAL,    ## 特殊 / 不可卖出（如敌人转化或 Boss 大招）
}

@export_group("基础信息")
@export var id: String = ""
@export var card_name: String = "新卡牌"
@export_multiline var description: String = ""
## 所属爪牙 ID（留空表示通用卡或敌方卡）
@export var owner_minion_id: String = ""
@export var cost: int = 1
@export var rarity: Rarity = Rarity.COMMON
## 商店基准价（回收时按 50% 计算）
@export var base_price: int = 20
## 敌人转化爪牙的专属卡设为 false（不可卖出）
@export var can_sell: bool = true

@export_group("战斗机制开关")
## true = 拼点牌；false = 非拼点牌（觉醒、超觉醒、纯功能/增益牌）
@export var needs_clash: bool = true
## 所属爪牙阵亡期间是否仍可打出（默认 false 变为废牌）
@export var usable_when_dead: bool = false
## 觉醒门槛：0 = 普通卡，3 = 情感≥3激活觉醒效果，5 = 情感≥5激活超觉醒效果
## 注意：未达标时仍可打出，但仅生效基础效果，不会觉醒
@export var awaken_emotion_level: int = 0
## 预留怪物暗牌开关：true = 入槽时翻面隐藏；Boss 特殊大招强制 false（始终可见）
@export var is_face_down: bool = false
## Boss 特殊全场大招标记（攻击所有人并与除牌手外所有存活爪牙拼点）
@export var is_mass_attack: bool = false

@export_group("多骰子配置（仅拼点牌需要）")
@export var dice_list: Array[DiceData] = []


## 计算商店回收价（默认 50%）
func get_sell_price() -> int:
	if not can_sell:
		return 0
	return int(floor(base_price * 0.5))


## 判断当前爪牙情感等级是否足以触发觉醒/超觉醒效果
func can_trigger_awakening(current_emotion_level: int) -> bool:
	if awaken_emotion_level <= 0:
		return false
	return current_emotion_level >= awaken_emotion_level
