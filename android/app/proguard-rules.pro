# Gene - December, 2, 2026: ProGuard / R8 keep rules for Flutter release builds
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**
# Gene - Dec, 25, 2026: keep tracelet, mobile_scanner, CameraX, and MLKit classes under R8 shrinking
-keep class com.tracelet.** { *; }
-keep class dev.steenbakker.mobile_scanner.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class androidx.camera.** { *; }
-dontwarn com.tracelet.**
-dontwarn com.google.mlkit.**
