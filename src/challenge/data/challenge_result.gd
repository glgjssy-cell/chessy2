class_name ChallengeResult
extends RefCounted
## 挑战结算契约：胜负档位、现金转移、卡牌掠夺与双方位移/入狱标记。

enum OutcomeTier {
	FORFEIT,         # 掷骰前主动认输（上贡 ¥300，战斗与入狱都不发生）
	DRAW,            # 点数持平（无资金转移）
	NORMAL_WIN,      # 净胜 1~3 点（败方上贡 ¥500 并入狱）
	DOMINATION_WIN,  # 净胜 4 点以上（同样上贡 ¥500 并入狱，仅演出更强）
	CONTRACT_BREACH, # 双骷髅 / 恶魔契约反噬（违约方入狱）
}

var tier: OutcomeTier = OutcomeTier.DRAW
var winner: PlayerState = null
var loser: PlayerState = null
var cash_transfer: int = 0
var stolen_card_id: String = ""
var send_attacker_to_jail: bool = false
var send_defender_to_jail: bool = false
var knockback_loser_steps: int = 0
var attacker_total: int = 0
var defender_total: int = 0
