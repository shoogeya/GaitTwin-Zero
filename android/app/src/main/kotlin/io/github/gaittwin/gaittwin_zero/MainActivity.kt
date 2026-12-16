package io.github.gaittwin.gaittwin_zero

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.github.gaittwin.gaittwin_zero.pose.PoseChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PoseChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }
}
