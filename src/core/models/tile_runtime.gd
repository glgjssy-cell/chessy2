class_name TileRuntime
extends RefCounted
## 单格运行时状态（归属人 + 建筑等级），与 TileConfig 静态配置分离。

var tile_id: int = 0
var owner_id: int = -1        # -1 表示无主
var building_level: int = 0   # 0~3
var has_roadblock: bool = false  # Phase 3：路障卡放置的临时拦截标记，触发后清除

func _init(p_tile_id: int = 0) -> void:
	tile_id = p_tile_id

## 破产清算：收回地产并清空建筑。
func reset_ownership() -> void:
	owner_id = -1
	building_level = 0
