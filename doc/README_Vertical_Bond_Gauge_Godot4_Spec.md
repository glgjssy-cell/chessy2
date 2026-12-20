# 大富翁 Demo — 方向 A 竖版纯视觉羁绊值槽 UI 套件接入说明（零文字纯图像）

## 1. 目录结构（直接解压合并至 Godot 工程 `res://`）

- `assets/sprites/ui/bond_gauge/ui_bond_gauge_under.png` (`72 x 288 px`, 黑曜石暗紫水晶空槽底板)
- `assets/sprites/ui/bond_gauge/ui_bond_gauge_fill.png` (`20 x 200 px`, 精确液柱内芯填充条，配合 `texture_progress_offset = Vector2(26, 58)` 实现 `0%~100%` 零死区线性增长)
- `assets/sprites/ui/bond_gauge/ui_bond_gauge_fill_fullcanvas.png` (`72 x 288 px`, 全画布同尺寸填充条备选版)
- `assets/sprites/ui/bond_gauge/ui_bond_gauge_over.png` (`72 x 288 px`, 鎏金双轨外框 + 25%/50%/75% 纯图形菱星刻度卡扣 + 玻璃弧面高光罩 + 顶部恶魔金翼皇冠水晶心主纹章)
- `assets/sprites/ui/bond_gauge/ui_bond_gauge_over_nocrest.png` (`72 x 288 px`, 去除顶部冠心的外框层，配合下方 4 阶动态冠心图集使用)
- `assets/sprites/ui/bond_gauge/ui_bond_crest_states.png` (`288 x 64 px`, 4 帧横排 `72 x 64` 顶部水晶心纯视觉觉醒差分：`0`冷晶暗紫 / `1`微温酒红 / `2`炽热绯红 / `3`满槽爆闪金星光环)
- `assets/sprites/ui/bond_gauge/ui_bond_liquid_meniscus.png` (`20 x 10 px`, 液面顶端浮动发光波纹冠，可选装饰)

## 2. Godot 4 `TextureProgressBar` 零代码偏差挂载参数

### 方案 A：极简 1 节点挂载（单个 `TextureProgressBar`）
- 推荐屏幕坐标：`position = Vector2(1186, 164)`（位于右侧对手栏下方、右下角掷骰面板上方，完全避开中央海岛环路；亦可置于左侧 `Vector2(24, 152)`）。
- `fill_mode = TextureProgressBar.FILL_BOTTOM_TO_TOP` (`3`)
- `min_value = 0.0`, `max_value = 100.0`
- `texture_under = preload("res://assets/sprites/ui/bond_gauge/ui_bond_gauge_under.png")`
- `texture_progress = preload("res://assets/sprites/ui/bond_gauge/ui_bond_gauge_fill.png")`
- `texture_progress_offset = Vector2(26, 58)`（使 `0` 精确对齐水晶管最底端 `y=258`，`25 / 50 / 75` 逐像素命中三组黄金菱星刻度，`100` 精确填满至管口 `y=58`！）
- `texture_over = preload("res://assets/sprites/ui/bond_gauge/ui_bond_gauge_over.png")`

### 方案 B：进阶纯视觉反馈挂载（顶部水晶心随进度 4 阶变色爆闪 + 浮动液面波纹）
将 `texture_over` 换为 `ui_bond_gauge_over_nocrest.png`，并在 `TextureProgressBar` 下挂载两个子节点：
1. `CrestStateSprite (Sprite2D)`：加载 `ui_bond_crest_states.png`，`centered = false`，`position = Vector2.ZERO`，`hframes = 4, vframes = 1`；当 `value` 处于 `[0..24, 25..59, 60..99, 100]` 时切换 `frame = 0 / 1 / 2 / 3`。
2. `MeniscusCap (TextureRect)`：加载 `ui_bond_liquid_meniscus.png`，`visible = (value > 1.0 and value < 99.5)`，实时更新 `position = Vector2(26, 58 + (1.0 - value / 100.0) * 200.0 - 5.0)`。
