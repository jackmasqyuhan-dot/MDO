class_name DiceData
extends Resource
## 单颗骰子的数据结构（固定点数，支持一张卡配置多颗骰子）

enum DiceType {
	ATTACK,   ## 进攻
	DEFENSE,  ## 防御
	COUNTER,  ## 反击
}

## 骰子类型：进攻 / 防御 / 反击
@export var dice_type: DiceType = DiceType.ATTACK

## 固定点数（无随机波动）
@export var fixed_value: int = 4

## 可选：这颗骰子拼赢/命中时附加的状态（如 "burn", "bleed", "strength"）
@export var apply_status_id: String = ""
@export var apply_status_stacks: int = 0


func get_type_name() -> String:
	match dice_type:
		DiceType.ATTACK:
			return "进攻"
		DiceType.DEFENSE:
			return "防御"
		DiceType.COUNTER:
			return "反击"
		_:
			return "未知"
