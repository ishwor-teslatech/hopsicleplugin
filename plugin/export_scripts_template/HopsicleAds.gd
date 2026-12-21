extends Node

## Autoload "HopsicleAds": a friendly GDScript wrapper over the Android
## singleton. Safe to call on desktop or in the editor: everything no-ops there.
##
## Typical use:
##   func _ready():
##       HopsicleAds.rewarded_earned.connect(_on_reward)
##       HopsicleAds.initialize()        # consent form (if needed) -> SDK init -> preload ads
##   ...
##   if HopsicleAds.is_rewarded_loaded(): HopsicleAds.show_rewarded()

signal consent_finished(can_request_ads: bool, error: String)
signal privacy_options_closed(error: String)
signal initialized

signal interstitial_loaded
signal interstitial_failed_to_load(error_code: int, error_message: String)
signal interstitial_shown
signal interstitial_failed_to_show(error_code: int, error_message: String)
signal interstitial_dismissed

signal rewarded_loaded
signal rewarded_failed_to_load(error_code: int, error_message: String)
signal rewarded_shown
signal rewarded_failed_to_show(error_code: int, error_message: String)
signal rewarded_dismissed
signal rewarded_earned(reward_type: String, amount: int)

const SINGLETON_NAME := "HopsicleAdMob"

# Google's official sample ad units: always fill, never count as invalid traffic.
const TEST_INTERSTITIAL_ID := "ca-app-pub-3940256099942544/1033173712"
const TEST_REWARDED_ID := "ca-app-pub-3940256099942544/5224354917"

## Reload a full-screen ad automatically after it closes or fails to show.
@export var auto_reload := true
## Delay before retrying a failed load (doubles on each failure, max 64 s).
var _retry_delay := {"interstitial": 2.0, "rewarded": 2.0}

var _plugin: Object


# _init, not _ready: every autoload is constructed before any of them is
# readied, so other autoloads can use this one in their own _ready().
func _init() -> void:
	if not Engine.has_singleton(SINGLETON_NAME):
		if OS.get_name() == "Android":
			push_warning("HopsicleAdMob singleton missing: enable the plugin and export with Gradle build.")
		return
	_plugin = Engine.get_singleton(SINGLETON_NAME)
	_plugin.connect("consent_finished", func(ok, err): consent_finished.emit(ok, err))
	_plugin.connect("privacy_options_closed", func(err): privacy_options_closed.emit(err))
	_plugin.connect("initialized", _on_initialized)

	_plugin.connect("interstitial_loaded", _on_loaded.bind("interstitial"))
	_plugin.connect("interstitial_failed_to_load", _on_failed_to_load.bind("interstitial"))
	_plugin.connect("interstitial_shown", func(): interstitial_shown.emit())
	_plugin.connect("interstitial_failed_to_show", _on_failed_to_show.bind("interstitial"))
	_plugin.connect("interstitial_dismissed", _on_dismissed.bind("interstitial"))

	_plugin.connect("rewarded_loaded", _on_loaded.bind("rewarded"))
	_plugin.connect("rewarded_failed_to_load", _on_failed_to_load.bind("rewarded"))
	_plugin.connect("rewarded_shown", func(): rewarded_shown.emit())
	_plugin.connect("rewarded_failed_to_show", _on_failed_to_show.bind("rewarded"))
	_plugin.connect("rewarded_dismissed", _on_dismissed.bind("rewarded"))
	_plugin.connect("rewarded_earned", func(type, amount): rewarded_earned.emit(type, amount))


func is_available() -> bool:
	return _plugin != null


## Shows the consent form if required, then starts the Mobile Ads SDK and
## starts the SDK preload policy (buffer of up to 6 interstitial and 6 rewarded ads).
func initialize() -> void:
	if _plugin == null:
		return
	var ids: PackedStringArray = _setting("test_device_ids", PackedStringArray())
	_plugin.initialize(ids, bool(_setting("debug_geography_eea", false)))


func is_initialized() -> bool:
	return _plugin != null and _plugin.is_initialized()


func can_request_ads() -> bool:
	return _plugin != null and _plugin.can_request_ads()


## Show a "Privacy settings" button in your options menu when this is true.
func is_privacy_options_required() -> bool:
	return _plugin != null and _plugin.is_privacy_options_required()


func show_privacy_options_form() -> void:
	if _plugin:
		_plugin.show_privacy_options_form()


func load_interstitial() -> void:
	if _plugin == null:
		return
	var id := _ad_unit("interstitial")
	if not id.is_empty():
		_plugin.load_interstitial(id)


func is_interstitial_loaded() -> bool:
	return _plugin != null and _plugin.is_interstitial_loaded()


func show_interstitial() -> void:
	if _plugin:
		_plugin.show_interstitial()


func load_rewarded() -> void:
	if _plugin == null:
		return
	var id := _ad_unit("rewarded")
	if not id.is_empty():
		_plugin.load_rewarded(id)


func is_rewarded_loaded() -> bool:
	return _plugin != null and _plugin.is_rewarded_loaded()


func show_rewarded() -> void:
	if _plugin:
		_plugin.show_rewarded()


# --- Firebase Analytics ----------------------------------------------------

func is_firebase_ready() -> bool:
	return _plugin != null and _plugin.is_firebase_ready()


## Event and param names: letters, digits and underscores, max 40 chars.
## Values: String, int, float or bool.
func log_event(event_name: String, params: Dictionary = {}) -> void:
	if _plugin:
		_plugin.log_event(event_name, params)


func set_user_property(property_name: String, value: String) -> void:
	if _plugin:
		_plugin.set_user_property(property_name, value)


func set_user_id(id: String) -> void:
	if _plugin:
		_plugin.set_user_id(id)


func set_analytics_collection_enabled(enabled: bool) -> void:
	if _plugin:
		_plugin.set_analytics_collection_enabled(enabled)


# --- Firebase Crashlytics --------------------------------------------------

func record_error(message: String) -> void:
	if _plugin:
		_plugin.record_error(message)


func crashlytics_log(message: String) -> void:
	if _plugin:
		_plugin.crashlytics_log(message)


# --- internals --------------------------------------------------------------

func _on_initialized() -> void:
	initialized.emit()
	load_interstitial()
	load_rewarded()


func _on_loaded(_id: String, format: String) -> void:
	_retry_delay[format] = 2.0
	if format == "interstitial":
		interstitial_loaded.emit()
	else:
		rewarded_loaded.emit()


func _on_failed_to_show(code: int, msg: String, format: String) -> void:
	if format == "interstitial":
		interstitial_failed_to_show.emit(code, msg)
	else:
		rewarded_failed_to_show.emit(code, msg)
	_maybe_reload(format)


func _on_dismissed(format: String) -> void:
	if format == "interstitial":
		interstitial_dismissed.emit()
	else:
		rewarded_dismissed.emit()
	_maybe_reload(format)


func _on_failed_to_load(_id: String, code: int, msg: String, format: String) -> void:
	if format == "interstitial":
		interstitial_failed_to_load.emit(code, msg)
	else:
		rewarded_failed_to_load.emit(code, msg)
	if auto_reload and is_initialized():
		var delay: float = _retry_delay[format]
		_retry_delay[format] = minf(delay * 2.0, 64.0)
		get_tree().create_timer(delay).timeout.connect(_load.bind(format))


func _maybe_reload(format: String) -> void:
	if auto_reload:
		_load(format)


func _load(format: String) -> void:
	if format == "interstitial":
		load_interstitial()
	else:
		load_rewarded()


func _ad_unit(format: String) -> String:
	if bool(_setting("use_test_ad_units", true)):
		return TEST_INTERSTITIAL_ID if format == "interstitial" else TEST_REWARDED_ID
	var id := str(_setting(format + "_ad_unit_id", ""))
	if id.is_empty():
		push_error("HopsicleAds: hopsicle_admob/android/%s_ad_unit_id is not set" % format)
	return id


func _setting(key: String, default: Variant) -> Variant:
	return ProjectSettings.get_setting("hopsicle_admob/android/" + key, default)
