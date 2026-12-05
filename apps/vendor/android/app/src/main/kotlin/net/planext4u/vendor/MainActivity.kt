package net.planext4u.vendor

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!flutterEngine.plugins.has(P4UAccountExportSavePlugin::class.java)) {
            flutterEngine.plugins.add(P4UAccountExportSavePlugin())
        }
    }
}
