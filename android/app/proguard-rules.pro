# The screenshot reader (ML Kit) creates these by name. Without their
# constructors it fails on the phone, in release builds only.
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); }
