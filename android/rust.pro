# UniFFI registers methods and resolves native symbols by their generated names.
-keep class uniffi.muntathir_core.** { *; }
-keep class com.sun.jna.** { *; }
-keep class * extends com.sun.jna.** { *; }

# JNA's optional desktop window helpers are unreachable on Android.
-dontwarn java.awt.Component
-dontwarn java.awt.GraphicsEnvironment
-dontwarn java.awt.HeadlessException
-dontwarn java.awt.Window
