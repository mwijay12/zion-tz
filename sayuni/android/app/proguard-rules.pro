# ─────────────────────────────────────────────────────────────────────────────
#  R8 / ProGuard rules for the Sayuni app
#
#  WHY EVERY LINE HERE EXISTS
#  --------------------------
#  `isMinifyEnabled = true` is what takes the release APK from ~200 MB down to
#  something installable, but R8 is a *guessing* tool: it removes everything it
#  cannot prove is reachable and renames everything it can. Code that is only
#  reached by reflection — which is most of a Flutter app's plugin surface —
#  looks unreachable. The result is not a build error; it is a crash on the
#  first feature that touches it, or worse, a feature that silently does
#  nothing.
#
#  So: every keep rule below names a plugin this app actually ships, and the
#  reason it needs keeping. Nothing is kept "just in case".
#
#  VERIFY AFTER ANY PROGUARD CHANGE: build a release APK and exercise
#  notifications, audio playback, Firebase auth/Firestore, file picking,
#  sqlite and notifications. Those are the reflective surfaces.
# ─────────────────────────────────────────────────────────────────────────────

# Flutter's embedding is reached from native code and must keep its names.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# ── Firebase ────────────────────────────────────────────────────────────────
# Firestore and Auth deserialize models reflectively; field names must survive.
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes InnerClasses,EnclosingMethod
-keepclassmembers class * {
    @com.google.firebase.firestore.* <fields>;
    @com.google.firebase.firestore.* <methods>;
}

# ── Audio (just_audio / audio_service / ExoPlayer) ──────────────────────────
# audio_service exposes a MediaBrowserService looked up by class name from the
# Android MediaSession framework; renaming it makes background audio dead.
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.just_audio.** { *; }
-keep class androidx.media3.** { *; }
-keep class androidx.media.** { *; }
-dontwarn androidx.media3.**
-dontwarn androidx.media.**

# ── Local storage & files ───────────────────────────────────────────────────
-keep class com.tekartik.sqflite.** { *; }
-keep class com.mr.flutter.plugin.filepicker.** { *; }

# ── Notifications ───────────────────────────────────────────────────────────
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.TypeAdapter

# ── Runtime-safe defaults ───────────────────────────────────────────────────
# Parcelable/Serializable get reconstructed by name.
-keepnames class * implements android.os.Parcelable
-keepnames class * implements java.io.Serializable
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    !static !transient <fields>;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}

# Native method bindings break silently when either side is renamed.
-keepclasseswithmembernames,includedescriptorclasses class * {
    native <methods>;
}

# Enums are read by name in several plugins.
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# Suppress noise from optional dependencies these libraries reference but which
# this app does not ship. Each is a compile-time-only reference.
-dontwarn org.slf4j.**
-dontwarn org.chromium.**
-dontwarn javax.annotation.**
-dontwarn kotlin.Unit
-dontwarn kotlinx.coroutines.**

# Keep line numbers so a crash report from a release build is diagnosable, and
# hide the original file names so the APK does not leak the source layout.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
