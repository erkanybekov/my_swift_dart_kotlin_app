package com.example.my_swift_dart_kotlin_app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.os.Build
import com.example.my_swift_dart_kotlin_app.widget.DoorSignWidgetProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Same channel and method names as DoorSignHomeScreen in Dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "door_sign/home_screen")
            .setMethodCallHandler { call, result ->
                val manager = AppWidgetManager.getInstance(this)
                val provider = ComponentName(this, DoorSignWidgetProvider::class.java)
                when (call.method) {
                    "status" -> result.success(
                        mapOf(
                            "pinned" to manager.getAppWidgetIds(provider).isNotEmpty(),
                            "canRequestPin" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                manager.isRequestPinAppWidgetSupported),
                        ),
                    )
                    // Opens the launcher's own dialog: the widget is added only if the user agrees.
                    "requestPin" -> result.success(
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            manager.isRequestPinAppWidgetSupported &&
                            manager.requestPinAppWidget(provider, null, null),
                    )
                    else -> result.notImplemented()
                }
            }
    }
}
