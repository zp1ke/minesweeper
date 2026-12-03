# Keep rules for the R8 release build (isMinifyEnabled = true).
# Flutter's own embedding ships consumer rules; these cover the parts that
# are reached through reflection from Java/Kotlin or via JNI.

# Flutter engine + embedding (plugin registrant, platform channels).
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Firebase / Google Play services: components instantiated by reflection.
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# Google Sign-In (credentials / play-services-auth).
-keep class androidx.credentials.** { *; }
-dontwarn androidx.credentials.**

# Kotlin metadata used by serialization/reflection in dependencies.
-dontwarn kotlin.**
-keepclassmembers class **$WhenMappings {
    <fields>;
}

# The Flutter embedding references Play Core (deferred components / app
# splitting), which this app does not ship. See missing_rules.txt output.
-dontwarn com.google.android.play.core.**
