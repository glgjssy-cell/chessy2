# 大富翁 Demo — 方向 A 2.5D 立体化「黑金契约监狱」与「暗黑塔罗秘宝商店」资产套件

为彻底解决平面贴花格子单薄的问题，本套件采用 **“等轴测专属底座格 (`64x40`) + 2.5D 立体地标建筑 (`64x64`) + 前后关押分层 / 一体式单图 (`64x72`)”** 三模式兼容架构，总包体仅 ~`28 KB`。

## 1. 目录结构（直接解压合并至 Godot 工程 `res://`）

- **专属地面底座格 (`assets/sprites/tiles/`, `64 x 40 px`, `centered = true, offset = Vector2(0, 4)`)**：
  - `tile_jail.png`：黑金铆钉警示灯路沿 + 铁格栅黄金镣铐监狱底座格
  - `tile_shop.png`：烫金路沿 + 魅紫星币迎宾毯商店底座格
- **2.5D 立体建筑驻留物 (`assets/sprites/buildings/`, `64 x 64 px`, 统一接地锚点 `(32, 48)`, `centered = true, offset = Vector2(0, -16)`)**：
  - `bldg_jail_cage.png`：全立体哥特黑金镂空铁牢笼（带红色警示灯与铁链大金锁拱门，铁栏间隙 100% 镂空透明）
  - `bldg_jail_courtyard.png`：半开放式 L 型后侧双面铁栏墙 + 探照灯 + 黄金铁球脚镣（正面敞开，路过时不遮挡小人）
  - `bldg_shop_kiosk.png`：2.5D 立体魅紫丝绒烫金暗黑塔罗秘宝商店亭（顶冠扇形金卡牌徽章 + 发光塔罗卡牌与水晶球展示柜台 + 四角暖金吊灯）
- **互动关押前后分层 (`assets/sprites/buildings/jail_layers/`, `64 x 64 px`, `offset = Vector2(0, -16)`)**：
  - `bldg_jail_back_walls.png`：牢房后侧铁栏墙与铁球脚镣（置于小人后方）
  - `bldg_jail_front_bars.png`：前景铁栏拱门与铁链大金锁遮挡层（当玩家入狱时叠加在小人前方 `z + 1`，实现“小人被真切锁在铁栏后方”的立体演出！）
- **极简 1 节点一体合成版 (`assets/sprites/tiles/combined_3d/`, `64 x 72 px`, `centered = true, offset = Vector2(0, -12)`)**：
  - `tile_jail_3d_cage.png`、`tile_jail_3d_courtyard.png`、`tile_shop_3d_kiosk.png`（若当前特殊格仅使用单个 `Sprite2D` 渲染，直接加载此 `64x72` 贴图并设 `offset = Vector2(0, -12)` 即可零代码改造获得完整 2.5D 立体建筑效果）。
