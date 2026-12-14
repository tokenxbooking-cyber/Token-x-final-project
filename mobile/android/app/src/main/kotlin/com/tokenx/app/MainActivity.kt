package com.tokenx.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val NOTIFICATION_CHANNEL = "com.tokenx.app/notifications"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NOTIFICATION_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "showNotification" -> {
                    val id = call.argument<Int>("id") ?: (System.currentTimeMillis() and 0x7FFFFFFF).toInt()
                    val title = call.argument<String>("title") ?: "TokenX"
                    val body = call.argument<String>("body") ?: ""
                    val shown = TokenXNotificationHelper.showAlertNotification(
                        context = applicationContext,
                        id = id,
                        title = title,
                        body = body
                    )
                    result.success(shown)
                }
                "onAppForeground" -> {
                    TokenXNotificationHelper.onAppForeground(applicationContext)
                    result.success(true)
                }
                "onAppBackground" -> {
                    TokenXNotificationHelper.onAppBackground(applicationContext)
                    result.success(true)
                }
                "setPushEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    TokenXNotificationHelper.setPushEnabled(applicationContext, enabled)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        TokenXNotificationHelper.onAppForeground(applicationContext)
    }

    override fun onStop() {
        TokenXNotificationHelper.onAppBackground(applicationContext)
        super.onStop()
    }
}
