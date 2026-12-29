# النبضة: قواعد R8
# إضافات Capacitor تُستدعى بأسمائها من الصفحة، فلا تُعاد تسميتها ولا تُحذف
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
-keep class com.getcapacitor.** { *; }
-keep class org.apache.cordova.** { *; }
-keep @com.getcapacitor.annotation.CapacitorPlugin class * { *; }
-keep public class * extends com.getcapacitor.Plugin { *; }
-keepclassmembers class * { @com.getcapacitor.PluginMethod public *; }
-keep class com.almaateeq.nabda.MainActivity { *; }
# عامل النبض اليومي يُنشئه WorkManager باسمه
-keep class com.almaateeq.nabda.PulseWorker { public <init>(android.content.Context, androidx.work.WorkerParameters); }
-dontwarn org.apache.cordova.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
