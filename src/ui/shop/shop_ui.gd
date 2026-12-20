class_name ShopUI
extends Control
## 商店界面：渲染货架、转发购买请求、保证关闭一定会发出 shop_closed 信号。
## 严禁在本脚本直接修改 cash / hand_cards，交易统一走 ShopService.try_purchase()。
## 卡牌卡面暂用项目已有卡牌贴图占位；商店格地图美术尚未接入。

signal shop_closed

const COLOR_GOLD: Color = Color(0.988235, 0.870588, 0.517647, 1)
const COLOR_BODY: Color = Color(0.968627, 0.945098, 0.890196, 1)
const COLOR_DIM: Color = Color(0.5, 0.5, 0.5, 0.75)

const TEX_FRAME: Texture2D = preload("res://assets/sprites/shop/ui_shop_card_frame.png")
const TEX_PRICE_TAG: Texture2D = preload("res://assets/sprites/shop/ui_shop_price_tag.png")
const TEX_BUY_NORMAL: Texture2D = preload("res://assets/sprites/shop/btn_shop_buy_normal.png")
const TEX_BUY_HOVER: Texture2D = preload("res://assets/sprites/shop/btn_shop_buy_hover.png")
const TEX_BUY_DISABLED: Texture2D = preload("res://assets/sprites/shop/btn_shop_buy_disabled.png")

# 占位卡面：复用已有道具卡贴图。
const TEX_ART_REMOTE: Texture2D = preload("res://assets/sprites/ui/card_remote_dice.png")
const TEX_ART_ROADBLOCK: Texture2D = preload("res://assets/sprites/ui/card_roadblock.png")
const TEX_ART_SHIELD: Texture2D = preload("res://assets/sprites/ui/card_rent_shield.png")
const TEX_ART_DECK: Texture2D = preload("res://assets/sprites/shop/icon_shop_deck.png")

@onready var money_label: Label = %MoneyLabel
@onready var deck_label: Label = %DeckLabel
@onready var dialogue_label: Label = %DialogueLabel
@onready var slots_container: HBoxContainer = %SlotsRow
@onready var leave_button: TextureButton = %LeaveButton

var _current_buyer: PlayerState
var _current_shelf: Array[ShopSlot] = []
var _service: ShopService
var _is_open: bool = false
var _slot_views: Array[Dictionary] = []

func _ready() -> void:
	_build_slot_views()
	leave_button.pressed.connect(_on_leave_pressed)
	hide()

func _build_slot_views() -> void:
	for i: int in range(3):
		var root: Control = Control.new()
		root.custom_minimum_size = Vector2(180.0, 356.0)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var frame: TextureRect = TextureRect.new()
		frame.texture = TEX_FRAME
		frame.position = Vector2.ZERO
		frame.size = Vector2(180.0, 250.0)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(frame)

		var art: TextureRect = TextureRect.new()
		art.position = Vector2(30.0, 26.0)
		art.size = Vector2(120.0, 160.0)
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(art)

		var name_label: Label = _make_label(Vector2(10.0, 198.0), Vector2(160.0, 30.0), 17, COLOR_GOLD)
		frame.add_child(name_label)

		var sold_label: Label = _make_label(Vector2(10.0, 90.0), Vector2(160.0, 40.0), 26, COLOR_GOLD)
		sold_label.text = "已售罄"
		sold_label.visible = false
		frame.add_child(sold_label)

		var price_tag: TextureRect = TextureRect.new()
		price_tag.texture = TEX_PRICE_TAG
		price_tag.position = Vector2(36.0, 256.0)
		price_tag.size = Vector2(108.0, 40.0)
		price_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(price_tag)

		var price_label: Label = _make_label(Vector2(6.0, 6.0), Vector2(96.0, 28.0), 18, COLOR_GOLD)
		price_tag.add_child(price_label)

		var buy_button: TextureButton = TextureButton.new()
		buy_button.texture_normal = TEX_BUY_NORMAL
		buy_button.texture_hover = TEX_BUY_HOVER
		buy_button.texture_pressed = TEX_BUY_HOVER
		buy_button.texture_disabled = TEX_BUY_DISABLED
		buy_button.position = Vector2(12.0, 304.0)
		buy_button.size = Vector2(156.0, 48.0)
		buy_button.pressed.connect(_on_slot_clicked.bind(i))
		root.add_child(buy_button)

		# 购买按钮文字：TextureButton 无 text 属性，叠一个居中 Label 子节点。
		# mouse_filter=IGNORE 由 _make_label 保证，不阻挡按钮点击。
		var buy_label: Label = _make_label(Vector2.ZERO, Vector2(156.0, 48.0), 20, COLOR_GOLD)
		buy_label.text = "购买"
		buy_button.add_child(buy_label)

		slots_container.add_child(root)
		_slot_views.append({
			"root": root,
			"frame": frame,
			"art": art,
			"name": name_label,
			"sold": sold_label,
			"price": price_label,
			"buy": buy_button,
		})

func _make_label(pos: Vector2, size: Vector2, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.position = pos
	label.size = size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func open_shop(buyer: PlayerState, shelf: Array[ShopSlot], service: ShopService) -> void:
	_current_buyer = buyer
	_current_shelf = shelf
	_service = service
	_is_open = true

	dialogue_label.text = "欢迎光临！挑选需要的战术卡牌吧。"
	_refresh_view()
	show()

## 供外部超时或异常状态强制关闭商店，防止 await 死锁。
func force_close() -> void:
	if not _is_open:
		return
	_is_open = false
	hide()
	shop_closed.emit()

func _on_slot_clicked(index: int) -> void:
	if not _is_open or _service == null:
		return
	var result: ShopService.RejectReason = _service.try_purchase(_current_buyer, _current_shelf, index)
	match result:
		ShopService.RejectReason.NONE:
			var card_name: String = _current_shelf[index].card.get_display_name()
			dialogue_label.text = "购买成功！[%s] 已放入卡包。" % card_name
		ShopService.RejectReason.NOT_ENOUGH_MONEY:
			dialogue_label.text = "现金不足，留点钱付过路费吧！"
		ShopService.RejectReason.HAND_FULL:
			dialogue_label.text = "手牌已达上限（%d张），无法继续购买。" % CardSystem.MAX_HAND_SIZE
		ShopService.RejectReason.ALREADY_SOLD:
			dialogue_label.text = "这张卡已经买过啦。"
		_:
			pass
	_refresh_view()

func _refresh_view() -> void:
	if _current_buyer != null:
		money_label.text = "持有资金: ¥%d" % _current_buyer.cash
		deck_label.text = "卡包容量: %d/%d" % [
			_current_buyer.hand_cards.size(), CardSystem.MAX_HAND_SIZE
		]

	for i: int in range(_slot_views.size()):
		var view: Dictionary = _slot_views[i]
		var root: Control = view["root"] as Control
		if i >= _current_shelf.size():
			root.hide()
			continue
		root.show()

		var slot: ShopSlot = _current_shelf[i]
		var card_data: ShopCardData = slot.card
		var can_afford: bool = _current_buyer != null and _current_buyer.cash >= slot.price

		var art: TextureRect = view["art"] as TextureRect
		art.texture = _texture_for_card(card_data.card_id)
		(view["name"] as Label).text = card_data.get_display_name()
		(view["price"] as Label).text = "$%d" % slot.price
		(view["sold"] as Label).visible = slot.is_sold

		var buy_button: TextureButton = view["buy"] as TextureButton
		buy_button.disabled = slot.is_sold
		var tint: Color = COLOR_DIM if slot.is_sold else (
			Color(0.75, 0.55, 0.55, 0.95) if not can_afford else Color.WHITE
		)
		(view["frame"] as TextureRect).modulate = tint
		art.modulate = tint
		buy_button.modulate = tint

func _texture_for_card(card_id: String) -> Texture2D:
	if card_id == CardSystem.ID_REMOTE_DICE:
		return TEX_ART_REMOTE
	if card_id == CardSystem.ID_ROADBLOCK:
		return TEX_ART_ROADBLOCK
	if card_id == CardSystem.ID_RENT_SHIELD:
		return TEX_ART_SHIELD
	return TEX_ART_DECK

func _on_leave_pressed() -> void:
	force_close()
