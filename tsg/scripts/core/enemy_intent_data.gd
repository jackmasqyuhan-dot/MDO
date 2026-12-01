class_name EnemyIntentData
extends Resource
## 怪物单独意图（单方面意图）：不可在玩家回合内被拼点去除，固定在怪物回合发动

enum IntentType {
	UNILATERAL_ATTACK,  ## 单方面攻击（被攻击爪牙以自身力量拼点）
	APPLY_STATUS,       ## 施加状态（燃烧 / 流血 等）
	GAIN_BLOCK,         ## 敌人自身获得格挡
	BUFF_SELF,          ## 敌人自身获得力量或强化
	SUMMON_MINION,      ## 召唤小怪（常用于 Boss 转阶段）
}

@export var intent_id: String = ""
@export var intent_name: String = "单独意图"
@export_multiline var description: String = ""
@export var intent_type: IntentType = IntentType.UNILATERAL_ATTACK

## 固定为 true：不可在玩家回合被拼点消除
@export var cannot_be_clashed: bool = true

## 数值（攻击伤害 / 格挡值 / 状态层数 / 召唤数量）
@export var value: int = 5
## 当 intent_type 为 APPLY_STATUS 或 BUFF_SELF 时使用的状态名（如 "burn", "bleed", "strength"）
@export var status_id: String = ""
## 当 intent_type 为 SUMMON_MINION 时召唤的敌人 ID
@export var summon_enemy_id: String = ""


func get_summary() -> String:
	match intent_type:
		IntentType.UNILATERAL_ATTACK:
			return "[单独意图·不可拼点] %s：发动 %d 点单方面攻击" % [intent_name, value]
		IntentType.APPLY_STATUS:
			return "[单独意图·不可拼点] %s：施加 %d 层 %s" % [intent_name, value, status_id]
		IntentType.GAIN_BLOCK:
			return "[单独意图·不可拼点] %s：获得 %d 点格挡" % [intent_name, value]
		IntentType.BUFF_SELF:
			return "[单独意图·不可拼点] %s：自身获得 %d 层 %s" % [intent_name, value, status_id]
		IntentType.SUMMON_MINION:
			return "[单独意图·不可拼点] %s：召唤 %d 名 %s" % [intent_name, value, summon_enemy_id]
		_:
			return "[单独意图] %s" % intent_name
