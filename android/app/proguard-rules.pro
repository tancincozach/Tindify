# ML Kit text recognition references optional script models as compileOnly.
# The bundled Latin model does not include them; keep the library classes and
# suppress missing-class errors for the optional languages.
-keep class com.google_mlkit_text_recognition.** { *; }
-keep class com.google.mlkit.vision.text.** { *; }
-dontwarn com.google.mlkit.vision.text.**
