# Glance makes action callbacks by reflection and tells widgets apart by class name.
-keep class * extends androidx.glance.appwidget.action.ActionCallback { <init>(); }
-keep class * extends androidx.glance.appwidget.GlanceAppWidget

# google_mlkit_text_recognition references optional script recognizers.
-dontwarn com.google.mlkit.vision.text.**
-keep class com.google.mlkit.** { *; }
