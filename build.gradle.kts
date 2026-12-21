// AGP matches Godot 4.7.2's Android build template (8.6.1).
// Kotlin is newer than the template's 2.1.21 because play-services-ads 25.x and
// firebase-analytics 24.x ship Kotlin 2.3/2.4 metadata, which only a 2.3+
// compiler can read. Godot's app module has no Kotlin sources in its exported
// flavours, so this does not affect the game build.
plugins {
    id("com.android.library") version "8.6.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.21" apply false
}
