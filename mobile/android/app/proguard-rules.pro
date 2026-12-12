# Release builds shrink the code. ML Kit (the document scanner) finds its parts by name while the
# app runs, so the shrinker must not remove or rename them, or the scanner fails to open.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.firebase.components.** { *; }
