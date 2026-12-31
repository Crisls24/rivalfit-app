# WorkManager (dependencia de ML Kit) crea estas clases por reflexion. Las
# reglas de sus versiones actuales conservan la clase pero no el constructor,
# y R8 lo elimina: la version release se cerraba al abrir.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.InputMerger { <init>(); }
