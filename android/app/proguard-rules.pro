# Flutter supplies embedding/plugin keep rules. No reflection in credential bridge.
-keepattributes Signature,InnerClasses,EnclosingMethod
-keep class app.ruqiclass.carp.IslandGuardService { public <init>(android.content.Context); *; }
-keep class app.ruqiclass.carp.IIslandGuard** { *; }
