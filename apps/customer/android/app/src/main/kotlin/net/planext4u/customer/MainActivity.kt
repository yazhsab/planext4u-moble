package net.planext4u.customer

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var adsConfigurationChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!flutterEngine.plugins.has(P4UAccountExportSavePlugin::class.java)) {
            flutterEngine.plugins.add(P4UAccountExportSavePlugin())
        }
        adsConfigurationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "net.planext4u/customer_admob_configuration",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method != "configuration") {
                    result.notImplemented()
                } else {
                    try {
                        val metadata = packageManager.getApplicationInfo(
                            packageName, PackageManager.GET_META_DATA,
                        ).metaData
                        result.success(mapOf(
                            "platform" to "Android",
                            "app_id" to (metadata?.getString("com.google.android.gms.ads.APPLICATION_ID") ?: ""),
                            "environment" to BuildConfig.FLAVOR,
                            "approved_for_production" to (BuildConfig.FLAVOR == "production" &&
                                metadata?.getBoolean("net.planext4u.ads.PRODUCTION_APPROVED", false) == true),
                        ))
                    } catch (_: Exception) {
                        result.error("ADS_CONFIGURATION_UNAVAILABLE", "Advertising configuration unavailable.", null)
                    }
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        adsConfigurationChannel?.setMethodCallHandler(null)
        adsConfigurationChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
