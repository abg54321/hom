# NEXUS Smart Home AI — Targeted R8 / ProGuard Rules

# Preserve source line numbers for crash symbolication with --split-debug-info
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# Flutter Embedding & JNI callbacks
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.embedding.**

# flutter_secure_storage (Android Keystore / Tink ciphers)
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.google.crypto.tink.**

# speech_to_text & geolocator platform channels
-keep class com.csdcorp.speech_to_text.** { *; }
-keep class com.baseflow.geolocator.** { *; }
