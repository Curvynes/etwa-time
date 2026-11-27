# Keep Room / WorkManager generated Database_Impl classes and workers
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.** { *; }
-keep class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
-keep class ch.bbcag.bbc_student.BackgroundRefreshWorker { *; }

# Keep WebView @JavascriptInterface methods (used by IsolatedWebViewFactory AsyncJsBridge for Outlook & TAM)
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keep class ch.bbcag.bbc_student.IsolatedWebViewFactory$** { *; }

# Keep flutter_local_notifications & Gson deserialization models
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keepattributes Signature,InnerClasses,EnclosingMethod

# Keep Tink / EncryptedSharedPreferences used by flutter_secure_storage
-keep class com.google.crypto.tink.** { *; }
-keep class androidx.security.crypto.** { *; }

# Keep Flutter embedding & generated plugin registrant
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Deferred Play Core classes referenced optionally by Flutter embedding
-dontwarn com.google.android.play.core.**

# Keep Android AppWidget providers and widget managers
-keep class ch.bbcag.bbc_student.BaseEtwaWidgetProvider { *; }
-keep class * extends ch.bbcag.bbc_student.BaseEtwaWidgetProvider { *; }
-keep class ch.bbcag.bbc_student.EtwaWidgetBootReceiver { *; }
-keep class ch.bbcag.bbc_student.EtwaWidgetStore { *; }
-keep class ch.bbcag.bbc_student.EtwaLockLiveCardManager { *; }
