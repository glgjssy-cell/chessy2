class_name ChallengeTargetFilter
extends RefCounted
## 纯静态无状态过滤器：统一剔除安全区、入狱、医院/休眠、破产与护盾豁免者。

## 返回当前格上所有可被 mover 发起挑战的有效对手（原样保留棋盘顺位）。
static func get_eligible_targets(board: Object, tile: Object, mover: Object) -> Array:
	if tile == null or board == null:
		return []
	# 1. 全局安全格（起点/医院等保护格）直接返回空数组
	if bool(tile.get("is_safe_zone")) == true:
		return []
	# 2. 发起者自身不可战斗时直接返回空
	if not is_actor_able_to_battle(mover):
		return []

	var raw_occupants: Array = board.get_players_on_tile(tile)
	var eligible: Array = []
	for candidate in raw_occupants:
		if candidate == null or candidate == mover:
			continue
		if _actor_id(candidate) == _actor_id(mover):
			continue
		# 过滤阶段直接剔除：破产、入狱、医院休眠、护盾/契约豁免
		if not is_actor_able_to_battle(candidate):
			continue
		if has_challenge_immunity(candidate):
			continue
		eligible.append(candidate)
	return eligible

static func is_actor_able_to_battle(player: Object) -> bool:
	if player == null:
		return false
	if bool(player.get("is_bankrupt")) == true:
		return false
	if bool(player.get("is_in_jail")) == true:
		return false
	if int(player.get("skip_turns")) > 0:
		return false
	var hospitalized: Variant = player.get("is_hospitalized")
	if hospitalized is bool and bool(hospitalized):
		return false
	return true

static func has_challenge_immunity(player: Object) -> bool:
	if player == null:
		return false
	if player.has_method("has_status"):
		return (
			bool(player.has_status(&"challenge_immunity"))
			or bool(player.has_status(&"shield_barrier"))
		)
	return bool(player.get("is_challenge_immune")) == true

static func _actor_id(player: Object) -> int:
	if player == null:
		return -1
	var value: Variant = player.get("player_id")
	if value == null:
		value = player.get("id")
	return int(value) if value != null else -1
