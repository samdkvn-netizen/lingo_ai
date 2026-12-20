# LINGO AI — Safe ProGuard / R8 rules for Release APK shrinking on Android

# Keep Flutter Engine & Plugin MethodChannels
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep LINGO AI native Android entrypoints (AudioRecord, Victory Share, Home Widget)
-keep class com.example.lingo_ai.MainActivity { *; }
-keep class com.example.lingo_ai.LingoHomeWidgetProvider { *; }

# Keep AndroidX FileProvider & AppWidget components
-keep class androidx.core.content.FileProvider { *; }

# Keep sqflite & flutter_tts plugin classes
-keep class com.tekartik.sqflite.** { *; }
-keep class com.tundralabs.fluttertts.** { *; }
-dontwarn io.flutter.embedding.**
