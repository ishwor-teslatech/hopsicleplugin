# HopsicleAdMob: Godot 4.7 Android plugin

AdMob **interstitial** and **rewarded** ads, Google **UMP consent** (GDPR/EEA/UK),
**Firebase Analytics** and **Firebase Crashlytics** for Godot 4.7 (Android plugin v2 format).

| Component | Version |
|---|---|
| Godot | 4.7.2 (`org.godotengine:godot:4.7.2.stable`) |
| Google Mobile Ads | `play-services-ads:25.5.0` |
| User Messaging Platform | `user-messaging-platform:4.0.0` |
| Firebase Analytics | `firebase-analytics:24.0.0` |
| Firebase Crashlytics | `firebase-crashlytics:20.0.6` |
| Min SDK | 24 (same as Godot 4.7) |

All versions live in one place, `plugin/build.gradle.kts`. The build substitutes
them into the .gdap dependency list.

## Build

```bash
./gradlew assemble
```

Output:
- `dist/addons/HopsicleAdMob/`: `plugin.cfg`, `export_plugin.gd` and the `HopsicleAds.gd` autoload.
- `dist/android/plugins/`: `HopsicleAdMob.aar` and `HopsicleAdMob.gdap`. The `.gdap` makes the plugin show up under **Export → Android → Plugins**.

## Install into a Godot project with the script

```bash
scripts/install_to_godot.sh ../bouncyblast \
  --interstitial ca-app-pub-XXX/ZZZ --rewarded ca-app-pub-XXX/ZZZ --app-id ca-app-pub-XXX~YYY
```

The script runs `./gradlew assemble` and copies the addon into `<project>/addons/HopsicleAdMob` and the AAR and `.gdap` into `<project>/android/plugins`. It then:
- enables the plugin
- registers the `HopsicleAds` autoload
- writes any IDs you pass
- turns on Gradle build and the **HopsicleAdMob** plugin for every Android preset

You can run it again safely. With no path it uses `$GODOT_PROJECT`, then `../bouncyblast`.
`SKIP_BUILD=1` skips the Gradle build. `--live-ads` / `--test-ads` toggle `use_test_ad_units`.
Close the project in the Godot editor before running it, because an open editor can overwrite `project.godot`.

If `google-services.json` is in the root of this repo, the script also copies it to
`<project>/android/`. You still have to run **Project → Install Android Build Template** by hand.

### Hopsicle (`../bouncyblast`)

```bash
scripts/install_to_godot.sh ../bouncyblast --app-id ca-app-pub-9959989023999646~7063938386
```

Add `--interstitial ca-app-pub-9959989023999646/NNNN --rewarded ca-app-pub-9959989023999646/MMMM`
once the ad unit IDs (with `/`, not `~`) are created in AdMob, and `--live-ads` for the store build.

## Install by hand

1. Copy `dist/addons/HopsicleAdMob` to `res://addons/HopsicleAdMob`.
2. Copy `dist/android/plugins/HopsicleAdMob.aar` and `.gdap` to `res://android/plugins/`.
3. **Project → Install Android Build Template**.
4. **Project Settings → Plugins**: enable *HopsicleAdMob*. This adds the `HopsicleAds`
   autoload and the `hopsicle_admob/android/*` settings.
5. **Export → Android preset**: turn on **Gradle Build → Use Gradle Build**, then tick **HopsicleAdMob** under **Plugins**.
6. Fill in the project settings under **hopsicle_admob/android/** (turn on *Advanced Settings* if they are hidden):

| Setting | What to put |
|---|---|
| `app_id` | AdMob App ID, `ca-app-pub-XXXX~YYYY`. The default is Google's sample ID. |
| `interstitial_ad_unit_id` | `ca-app-pub-XXXX/ZZZZ` |
| `rewarded_ad_unit_id` | `ca-app-pub-XXXX/ZZZZ` |
| `use_test_ad_units` | Leave **on** while developing. Turn off only for the store build. |
| `test_device_ids` | Hashed device IDs from logcat (`Use RequestConfiguration...setTestDeviceIds(Arrays.asList("…"))`). |
| `debug_geography_eea` | On = test devices see the EEA consent form. |
| `google_services_json` | Path to the Firebase config, default `res://android/google-services.json`. |

### Firebase

Download `google-services.json` from the Firebase console. The Android app's package name
there must match the export preset's **Package → Unique Name**. Put the file at
`res://android/google-services.json`.

You do **not** need to edit Gradle files. On each export the plugin reads the JSON and writes
`android/build/res/values/hopsicle_firebase_values.xml`. That is the same set of resources
the `google-services` Gradle plugin generates, so Firebase starts up on its own. If the file is
missing, the export still works and both Analytics and Crashlytics calls do nothing.

Crashlytics automatically collects uncaught Java/Kotlin exceptions when Firebase is configured.
Collection is independent of ad consent and the Analytics toggle. Native engine crashes and
GDScript errors are outside automatic coverage. For the stock unminified Godot template,
the exporter generates a unique Crashlytics build ID. It does not upload R8 mappings.

To verify reporting, run these calls once on Android, restart the app online, then check
Firebase Console → Crashlytics for the non-fatal issue. Avoid personal data in messages.

```gdscript
HopsicleAds.crashlytics_log("Loading level")
HopsicleAds.record_error("Crashlytics test")
```

To have AdMob ad revenue show up in Analytics, link the AdMob app to the Firebase project in the AdMob console.

## Use from GDScript

```gdscript
func _ready() -> void:
	HopsicleAds.consent_finished.connect(func(ok, err): print("consent ok=", ok, " ", err))
	HopsicleAds.rewarded_earned.connect(_on_reward)
	HopsicleAds.initialize()   # consent form if needed -> SDK init -> starts preloading both ad types

func _on_level_complete() -> void:
	HopsicleAds.log_event("level_complete", {"level": 3, "time": 41.5})
	if HopsicleAds.is_interstitial_loaded():
		HopsicleAds.show_interstitial()

func _on_watch_ad_button_pressed() -> void:
	if HopsicleAds.is_rewarded_loaded():
		HopsicleAds.show_rewarded()

func _on_reward(type: String, amount: int) -> void:
	coins += amount

# Options menu: show a "Privacy settings" button only when required (EEA/UK).
func _on_options_opened() -> void:
	$PrivacyButton.visible = HopsicleAds.is_privacy_options_required()
```

Ads are preloaded by the Mobile Ads SDK's preload policy, with a buffer of up to 6 ads per format
(`PRELOAD_BUFFER_SIZE` in `HopsicleAdMob.kt`). The SDK refills the buffer after each ad is shown and retries failed loads itself.
`loaded` signals fire per preloaded ad, so `is_*_loaded()` stays true while any ad is buffered. On desktop and in the editor every call does nothing.

### Signals (`HopsicleAds`)

`consent_finished(can_request_ads, error)`, `privacy_options_closed(error)`, `initialized`,
`interstitial_loaded`, `interstitial_failed_to_load(code, msg)`, `interstitial_shown`,
`interstitial_failed_to_show(code, msg)`, `interstitial_dismissed`,
`rewarded_loaded`, `rewarded_failed_to_load(code, msg)`, `rewarded_shown`,
`rewarded_failed_to_show(code, msg)`, `rewarded_dismissed`, `rewarded_earned(type, amount)`.

The raw singleton (`Engine.get_singleton("HopsicleAdMob")`) has the same methods and also
passes the ad unit ID in its load signals.

## Layout

```
plugin/src/main/java/com/hyperlane/hopsicle/admob/HopsicleAdMob.kt       Android side (GodotPlugin)
plugin/export_scripts_template/export_plugin.gd             Editor/export plugin
plugin/export_scripts_template/HopsicleAds.gd              Autoload wrapper
plugin/build.gradle.kts                                     Versions + packaging tasks
```

## Notes

- The plugin is built with Kotlin 2.4. play-services-ads 25.x and firebase-analytics 24.x
  ship Kotlin 2.3/2.4 metadata. Godot's template uses Kotlin 2.1.21, but its exported app
  has only Java sources, so that difference does not affect the game build.
- Publish an `app-ads.txt` on the developer website listed in your store entry.
