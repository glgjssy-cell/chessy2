class_name DialogueRule
extends Resource
## 条件化情感对话规则。纯 Resource，便于后续改为 .tres 配置。

enum TriggerType {
	MATCH_START,        # 开局寒暄
	PASS_START,         # 途经起点领工资
	PROPERTY_BOUGHT,    # 买地或升级成功
	TOLL_PAID,          # 过路费交易（核心戏剧冲突）
	NEAR_BANKRUPT,      # 任一方现金低于 1500
	MATCH_END,          # 破产分出胜负
	CARD_USED_AGAINST,  # 路障拦截 / 免租护盾规避房租
	ROADBLOCK_HIT,      # 踩中路障被迫停下
	PRISON_STAY,      # 进入监狱或因禁足跳过回合
	CHANCE_DRAWN        # 抽中命运事件
}

enum Mode { BARK, MODAL }

@export var rule_id: String = ""
@export var trigger_type: TriggerType = TriggerType.PASS_START
@export var mode: Mode = Mode.BARK
@export var priority: int = 10
@export var once_per_game: bool = false
@export var cooldown_turns: int = 2

# --- 条件过滤 ---
## -1 不限；0 触发者是人类；1 触发者是 AI。
@export var actor_is_ai: int = -1
## 单次过路费占付款方付款前现金的比例下限。
@export var min_toll_ratio: float = 0.0
## Phase 3：兴奋值区间过滤（闭区间 0~100），用于高兴奋（>60）敌对差分。
@export var min_excitement: int = -999
@export var max_excitement: int = 999

# --- 演出内容：每项含 speaker_name / emotion / text ---
@export var lines: Array[Dictionary] = []

## Phase 3：MODAL 末尾的分支选项。仅 Mode.MODAL 生效，BARK 会被忽略。
## 每项固定结构：
## {
##   "choice_text": String,       # 按钮文本
##   "excitement_delta": int,      # 兴奋值变化值
##   "effect_tag": String,        # 玩法联动标签，如 "discount_30" / "none"
##   "reply_emotion": String,     # 选完后对手切换的情绪
##   "reply_text": String         # 选完后对手追加的 1 句回应台词
## }
@export var choices: Array[Dictionary] = []

## 无选项 MODAL 的默认玩法效果标签（如 "discount_30"）；有选项时忽略此字段。
@export var default_effect_tag: String = "none"
