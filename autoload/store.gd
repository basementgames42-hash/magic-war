extends Node
# Store: the one place the game talks to a real-money store. Everything else
# only uses is_available(), price_text(), buy() and restore().
#
# Four modes, picked at startup:
#   PLAY  - Android builds with the Google Play Billing plugin
#           (addons/GodotGooglePlayBilling). Products are the ids in
#           ShopCatalog.GEM_PACKS (consumable) and ShopCatalog.UNLOCK_ALL
#           (one-time), created with the same ids in the Play Console.
#   APPLE - iOS builds, through StoreKit 2 with the godot-iap plugin
#           (addons/godot-iap). Same product ids, created in App Store
#           Connect: the gem packs as Consumable, unlock_all as Non-Consumable.
#   TEST - debug builds on desktop / in the editor: a labelled TEST checkout
#          that charges nothing.
#   OFF  - everything else (the Web build, desktop releases): the Shop hides
#          the real-money offers. Gems still come from Daily Quests.
#
# How a purchase is handled, on both stores (also for ones that were
# interrupted, e.g. the app closed mid-purchase, or a slow payment method that
# clears later; the store hands those back at the next start):
#   1. Check it: completed (not pending), for this app, and signed by the store
#      (Google: PLAY_LICENSE_KEY; Apple: StoreKit 2's own signature check).
#      A failed check is never granted.
#   2. Grant it once: the purchase token / transaction id is saved, so the
#      same purchase can never give gems twice.
#   3. Tell the store it was delivered: gem packs are consumed so they can be
#      bought again, Unlock Everything is acknowledged / finished. Play refunds
#      purchases not confirmed within 3 days and StoreKit replays unfinished
#      ones, so this is retried at every start.

# Your app's licence key: Play Console > your app > Monetize with Play >
# Monetization setup > "Licensing" (a long base64 string). Release builds
# refuse purchases until it is set; debug builds skip the signature check.
const PLAY_LICENSE_KEY: String = ""
const PACKAGE_NAME: String = "com.basementgames.magicwar"
# The purchase checker (server/purchase-verifier, a Cloudflare Worker), e.g.
# "https://magic-war-purchases.<your-subdomain>.workers.dev/verify". When set,
# every new purchase is confirmed with Google / Apple by the server before it
# is granted; if the server can't be reached the purchase stays unfinished and
# is tried again later. Empty = on-device checks only.
const VERIFY_URL: String = ""
const VERIFY_TIMEOUT: float = 15.0

enum Mode { OFF, TEST, PLAY, APPLE }

var mode: Mode = Mode.OFF
var busy: bool = false
var on_finished: Callable
var product: Dictionary = {}
var test_checkout: CanvasLayer = null

# Play state
var billing: Node = null          # The plugin's BillingClient
var connected: bool = false
var prices: Dictionary = {}       # product id -> price in the player's currency, e.g. "€1,09"
var buying: String = ""           # Product id of the purchase in progress
var restore_callback: Callable
var retry_delay: float = 5.0
var verify_key: CryptoKey = null
var verify_url: String = VERIFY_URL  # A var so tests can point it at a local server

# Apple state
var iap: Node = null              # godot-iap's GodotIapWrapper

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Engine.has_singleton("GodotGooglePlayBilling"):
		mode = Mode.PLAY
		start_play()
	elif OS.has_feature("ios") and ClassDB.class_exists("GodotIap"):
		mode = Mode.APPLE
		start_apple()
	elif OS.is_debug_build() and not OS.has_feature("web") and not OS.has_feature("mobile"):
		mode = Mode.TEST

func product_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for pack in ShopCatalog.GEM_PACKS:
		ids.append(pack["id"])
	ids.append(ShopCatalog.UNLOCK_ALL["id"])
	return ids

func is_available() -> bool:
	match mode:
		Mode.TEST: return true
		Mode.PLAY, Mode.APPLE: return connected and not prices.is_empty()
	return false

func price_text(product_id: String) -> String:
	# The store's own price (local currency); the catalog's as a fallback.
	if prices.has(product_id):
		return prices[product_id]
	var item: Dictionary = catalog_item(product_id)
	return item.get("price", "")

func catalog_item(product_id: String) -> Dictionary:
	return ShopCatalog.UNLOCK_ALL if product_id == ShopCatalog.UNLOCK_ALL["id"] \
		else ShopCatalog.gem_pack(product_id)

func buy(product_id: String, finished: Callable) -> void:
	# Calls finished(paid: bool) once the checkout closes. On success the gems
	# are already added and saved.
	if busy or not is_available():
		return
	product = catalog_item(product_id)
	if product.is_empty():
		return
	busy = true
	on_finished = finished
	if mode == Mode.TEST:
		show_test_checkout()
		return
	buying = product_id
	if mode == Mode.APPLE:
		# The outcome arrives through purchase_updated / purchase_error.
		iap.request_purchase({"requestPurchase": {"apple": {"sku": product_id}}, "type": "in-app"})
		return
	var result: Dictionary = billing.purchase(product_id)
	if int(result.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		buying = ""
		finish(false)
	# Otherwise the result comes back through on_purchase_updated.

func restore(finished: Callable) -> void:
	# "Restore Purchases": asks the store for everything this account owns and
	# gives back Unlock Everything. finished(found: bool).
	match mode:
		Mode.PLAY:
			if not connected:
				finished.call(false)
				return
			restore_callback = finished
			billing.query_purchases(BillingClient.ProductType.INAPP)
		Mode.APPLE:
			if not connected:
				finished.call(false)
				return
			restore_apple(finished)
		Mode.TEST:
			finished.call(GameData.has_everything())
		_:
			finished.call(false)

func finish(paid: bool) -> void:
	busy = false
	if test_checkout:
		test_checkout.queue_free()
		test_checkout = null
	if mode == Mode.TEST and paid:
		grant(product["id"])
	if on_finished.is_valid():
		on_finished.call(paid)

func grant(product_id: String) -> void:
	var item: Dictionary = catalog_item(product_id)
	if item.has("gems"):
		GameData.add_gems(item["gems"])  # Saves
	elif product_id == ShopCatalog.UNLOCK_ALL["id"]:
		GameData.unlock_everything()

# --- Google Play -------------------------------------------------------------

func start_play() -> void:
	billing = load("res://addons/GodotGooglePlayBilling/BillingClient.gd").new()
	add_child(billing)
	billing.connected.connect(_on_connected)
	billing.disconnected.connect(_on_disconnected)
	billing.connect_error.connect(func(_code, _msg): _on_disconnected())
	billing.query_product_details_response.connect(_on_product_details)
	billing.query_purchases_response.connect(_on_purchases_listed)
	billing.on_purchase_updated.connect(_on_purchase_updated)
	billing.consume_purchase_response.connect(_on_confirmed)
	billing.acknowledge_purchase_response.connect(_on_confirmed)
	if PLAY_LICENSE_KEY != "":
		verify_key = CryptoKey.new()
		var pem: String = "-----BEGIN PUBLIC KEY-----\n%s\n-----END PUBLIC KEY-----" % PLAY_LICENSE_KEY
		if verify_key.load_from_string(pem, true) != OK:
			verify_key = null
			push_error("Store: PLAY_LICENSE_KEY could not be read")
	billing.start_connection()

func _on_connected() -> void:
	connected = true
	retry_delay = 5.0
	billing.query_product_details(product_ids(), BillingClient.ProductType.INAPP)
	billing.query_purchases(BillingClient.ProductType.INAPP)  # Finish anything left over

func _on_disconnected() -> void:
	connected = false
	if busy and buying != "":
		buying = ""
		finish(false)
	get_tree().create_timer(retry_delay, true, false, true).timeout.connect(billing.start_connection)
	retry_delay = minf(retry_delay * 2.0, 120.0)

func _on_product_details(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		return
	for details in response.get("product_details", []):
		var id: String = str(details.get("product_id", ""))
		var price: String = find_price(details)
		if id != "" and price != "":
			prices[id] = price

static func find_price(data: Variant) -> String:
	# The first "formatted_price" anywhere inside a product's details (its
	# one-time purchase offer).
	if data is Dictionary:
		if data.has("formatted_price"):
			return str(data["formatted_price"])
		for value in data.values():
			var found: String = find_price(value)
			if found != "":
				return found
	elif data is Array:
		for value in data:
			var found: String = find_price(value)
			if found != "":
				return found
	return ""

func _on_purchases_listed(response: Dictionary) -> void:
	var ok: bool = int(response.get("response_code", -1)) == BillingClient.BillingResponseCode.OK
	var found_unlock: bool = false
	if ok:
		for purchase in response.get("purchases", []):
			if await handle_purchase(purchase) and ShopCatalog.UNLOCK_ALL["id"] in purchase.get("product_ids", []):
				found_unlock = true
	if restore_callback.is_valid():
		var callback: Callable = restore_callback
		restore_callback = Callable()
		callback.call(found_unlock)

func _on_purchase_updated(response: Dictionary) -> void:
	var code: int = int(response.get("response_code", -1))
	var granted: bool = false
	if code == BillingClient.BillingResponseCode.OK:
		for purchase in response.get("purchases", []):
			if await handle_purchase(purchase) and buying in purchase.get("product_ids", []):
				granted = true
	elif code == BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED:
		billing.query_purchases(BillingClient.ProductType.INAPP)  # Owned already: restore it
		granted = buying == ShopCatalog.UNLOCK_ALL["id"]
	if busy and buying != "":
		buying = ""
		finish(granted)

func handle_purchase(purchase: Dictionary) -> bool:
	# True once this purchase's reward is in the save (now or earlier).
	if int(purchase.get("purchase_state", 0)) != BillingClient.PurchaseState.PURCHASED:
		return false  # PENDING: Play sends it again once the payment clears
	if not verified(purchase):
		push_error("Store: purchase failed verification, not granted")
		return false
	var token: String = str(purchase.get("purchase_token", ""))
	var ids: Array = Array(purchase.get("product_ids", []))
	if not GameData.has_purchase_token(token):
		# New purchase: the purchase checker confirms it with Google first.
		for id in ids:
			if await server_check("android", str(id), token) != Check.VALID:
				return false  # Not confirmed (yet): left unconsumed, retried later
		if GameData.has_purchase_token(token):
			pass  # Granted meanwhile by an overlapping call
		else:
			for id in ids:
				grant(str(id))
			GameData.record_purchase_token(token)  # Saves
	# Tell Play it was delivered (retried at every start until it sticks).
	if ShopCatalog.UNLOCK_ALL["id"] in ids:
		if not bool(purchase.get("is_acknowledged", false)):
			billing.acknowledge_purchase(token)
	else:
		billing.consume_purchase(token)
	return true

func verified(purchase: Dictionary) -> bool:
	if str(purchase.get("package_name", PACKAGE_NAME)) != PACKAGE_NAME:
		return false
	if verify_key == null:
		# No licence key yet: fine while testing, never in a release build.
		return OS.is_debug_build()
	var data: PackedByteArray = str(purchase.get("original_json", "")).to_utf8_buffer()
	var signature: PackedByteArray = Marshalls.base64_to_raw(str(purchase.get("signature", "")))
	if data.is_empty() or signature.is_empty():
		return false
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA1)
	hash_ctx.update(data)
	return Crypto.new().verify(HashingContext.HASH_SHA1, hash_ctx.finish(), signature, verify_key)

func _on_confirmed(_response: Dictionary) -> void:
	pass  # A failure is retried by the purchase list at the next start

# --- Server check (both stores) -------------------------------------------------

enum Check { VALID, INVALID, RETRY }

func server_check(platform: String, product_id: String, token: String) -> Check:
	# Asks the purchase checker. No VERIFY_URL = nothing to ask (VALID).
	if verify_url == "":
		return Check.VALID
	var http := HTTPRequest.new()
	http.timeout = VERIFY_TIMEOUT
	add_child(http)
	var body: String = JSON.stringify({"platform": platform, "productId": product_id,
		"token": token, "installId": GameData.get_install_id()})
	var err: int = http.request(verify_url,["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
	if err != OK:
		http.queue_free()
		return Check.RETRY
	var result: Array = await http.request_completed
	http.queue_free()
	var code: int = result[1]
	var text: String = (result[3] as PackedByteArray).get_string_from_utf8()
	if result[0] != HTTPRequest.RESULT_SUCCESS or text == "":
		return Check.RETRY  # Offline / server down: keep the purchase, try later
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return Check.RETRY
	if bool(data.get("valid", false)):
		return Check.VALID
	if code >= 500 or bool(data.get("retry", false)):
		return Check.RETRY
	push_error("Store: purchase checker refused %s (%s)" % [product_id, data.get("reason", "")])
	return Check.INVALID

# --- Apple (StoreKit 2 via godot-iap) ----------------------------------------

func start_apple() -> void:
	iap = load("res://addons/godot-iap/godot_iap.gd").new()
	add_child(iap)  # Its _ready finds the native StoreKit plugin
	iap.purchase_updated.connect(_on_apple_purchase)
	iap.purchase_error.connect(_on_apple_error)
	connected = await iap.init_connection()
	if not connected:
		# No store right now (offline, restricted device): try again later.
		get_tree().create_timer(retry_delay, true, false, true).timeout.connect(start_apple_again)
		retry_delay = minf(retry_delay * 2.0, 120.0)
		return
	retry_delay = 5.0
	var types: Script = load("res://addons/godot-iap/types.gd")
	var request = types.ProductRequest.from_dict({"skus": Array(product_ids()), "type": "in-app"})
	var products: Array = await iap.fetch_products(request)
	for p in products:
		if p.id != "" and p.display_price != "":
			prices[p.id] = p.display_price
	# Finish anything left over (a purchase interrupted last time, or Unlock
	# Everything bought on another device with this Apple ID).
	for purchase in await iap.get_available_purchases():
		await handle_apple_purchase(purchase.to_dict())

func start_apple_again() -> void:
	if not connected and iap:
		iap.queue_free()
		iap = null
		start_apple()

func _on_apple_purchase(purchase: Dictionary) -> void:
	var ids: Array = [str(purchase.get("productId", ""))]
	var granted: bool = await handle_apple_purchase(purchase)
	if busy and buying in ids:
		buying = ""
		finish(granted)

func _on_apple_error(error: Dictionary) -> void:
	# Cancelled, failed, or already in progress: nothing was charged.
	if busy and buying != "":
		buying = ""
		finish(false)
	if str(error.get("code", "")) != "user-cancelled":
		push_warning("Store: App Store error %s: %s" % [error.get("code", ""), error.get("message", "")])

func handle_apple_purchase(purchase: Dictionary) -> bool:
	# True once this purchase's reward is in the save (now or earlier).
	if str(purchase.get("purchaseState", "")) != "purchased":
		return false  # Pending (e.g. Ask to Buy): StoreKit sends it again when approved
	var product_id: String = str(purchase.get("productId", ""))
	var transaction: String = str(purchase.get("transactionId", purchase.get("id", "")))
	if product_id == "" or transaction == "" or catalog_item(product_id).is_empty():
		return false
	# StoreKit 2 checks Apple's signature on the device; never grant a
	# transaction it could not verify.
	if not await iap.is_transaction_verified_ios(product_id):
		push_error("Store: App Store transaction failed verification, not granted")
		return false
	var token: String = "ios:" + transaction
	if not GameData.has_purchase_token(token):
		# New purchase: the purchase checker confirms it with Apple first.
		if await server_check("ios", product_id, transaction) != Check.VALID:
			return false  # Not confirmed (yet): left unfinished, StoreKit replays it
		if not GameData.has_purchase_token(token):  # Not granted meanwhile
			grant(product_id)
			GameData.record_purchase_token(token)  # Saves
	# Tell StoreKit it was delivered (unfinished transactions come back at
	# every start, so a failure here is retried).
	var consumable: bool = product_id != ShopCatalog.UNLOCK_ALL["id"]
	await iap.finish_transaction_dict(purchase, consumable)
	return true

func restore_apple(finished: Callable) -> void:
	# Restore Purchases: may show Apple's sign-in sheet. Afterwards the owned
	# purchases are listed and Unlock Everything is given back if it is there.
	var result = await iap.restore_purchases()
	var found: bool = false
	if result.success:
		for purchase in await iap.get_available_purchases():
			var data: Dictionary = purchase.to_dict()
			if await handle_apple_purchase(data) and str(data.get("productId", "")) == ShopCatalog.UNLOCK_ALL["id"]:
				found = true
	finished.call(found)

# --- Test checkout (editor / desktop debug builds) ---------------------------

func show_test_checkout() -> void:
	test_checkout = CanvasLayer.new()
	test_checkout.layer = 100
	add_child(test_checkout)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	test_checkout.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	test_checkout.add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"BannerPanel"
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	var heading := Label.new()
	heading.text = "TEST CHECKOUT"
	heading.theme_type_variation = &"HeadingLabel"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var body := Label.new()
	var what: String = ("%d gems" % product["gems"]) if product.has("gems") else "everything unlocked"
	body.text = "%s: %s for %s\nThis is a test. No money is charged." % [
		product["name"], what, product["price"]]
	body.theme_type_variation = &"DarkLabel"
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(body)
	var pay := Button.new()
	pay.text = "Buy (test)"
	pay.custom_minimum_size = Vector2(380, 66)
	pay.pressed.connect(finish.bind(true))
	column.add_child(pay)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.theme_type_variation = &"RedButton"
	cancel.custom_minimum_size = Vector2(380, 66)
	cancel.pressed.connect(finish.bind(false))
	column.add_child(cancel)
	cancel.grab_focus()
