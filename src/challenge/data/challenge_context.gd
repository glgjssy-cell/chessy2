class_name ChallengeContext
extends RefCounted
## 单场挑战的上下文：发起者、防守者、格点、底注与临时博弈标记。

var attacker: PlayerState
var defender: PlayerState
var tile: ChallengeTileSite
var base_stake: int = 200
var stake_multiplier: float = 1.0
var is_defender_property: bool = false

func _init(
	p_attacker: PlayerState,
	p_defender: PlayerState,
	p_tile: ChallengeTileSite,
	p_stake: int
) -> void:
	attacker = p_attacker
	defender = p_defender
	tile = p_tile
	base_stake = p_stake
	if p_tile != null and p_tile.get_owner_id() == p_defender.player_id:
		is_defender_property = true
