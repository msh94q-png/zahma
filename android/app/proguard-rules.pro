# Google Mobile Ads pulls in WorkManager, whose Room database classes are created by reflection.
# Without these rules R8 strips them and the release app crashes at launch.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.** { *; }
-dontwarn androidx.work.**
