# MediaPipe Tasks reads its protobuf messages and JNI-bound classes by
# reflection; R8 must not rename or strip them.
-keep class com.google.mediapipe.** { *; }
-keep class com.google.protobuf.** { *; }
-dontwarn com.google.mediapipe.**
-dontwarn com.google.protobuf.**
# Annotations referenced by MediaPipe/AutoValue that are not on the runtime classpath.
-dontwarn javax.lang.model.**
-dontwarn com.google.auto.value.**
-dontwarn javax.annotation.**
# Flogger (MediaPipe's logger) identifies its caller by walking the stack and
# fails in Graph.<clinit> if its classes are renamed.
-keep class com.google.common.flogger.** { *; }
-dontwarn com.google.common.flogger.**
