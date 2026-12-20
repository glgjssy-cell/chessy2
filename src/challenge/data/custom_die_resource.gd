class_name CustomDieResource
extends Resource
## 角色专属骰子配置（建议存为 .tres）。faces 长度固定为 6。

@export var die_name: String = "标准六面骰"
@export var faces: Array[DieFaceData] = []

func roll_face(rng: RandomNumberGenerator) -> DieFaceData:
	assert(faces.size() > 0, "CustomDieResource 至少需要配置 1 个骰面")
	return faces[rng.randi_range(0, faces.size() - 1)]
