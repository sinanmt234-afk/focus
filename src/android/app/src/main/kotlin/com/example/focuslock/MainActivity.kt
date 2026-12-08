package com.example.focuslock

import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "focuslock/native")
            .setMethodCallHandler { call, result ->
                val prefs = getSharedPreferences("focus", MODE_PRIVATE)
                when (call.method) {
                    "getApps" -> {
                        val pm = packageManager
                        val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                        val list = pm.queryIntentActivities(i, 0)
                            .map { it.activityInfo.packageName to it.loadLabel(pm).toString() }
                            .filter { it.first != packageName }
                            .distinctBy { it.first }
                            .sortedBy { it.second.lowercase() }
                            .map { mapOf("id" to it.first, "name" to it.second) }
                        result.success(list)
                    }
                    "startSession" -> {
                        val apps = call.argument<List<String>>("apps") ?: emptyList()
                        val end = (call.argument<Number>("end") ?: 0).toLong()
                        prefs.edit().putStringSet("apps", apps.toSet()).putLong("end", end).apply()
                        result.success(null)
                    }
                    "getSession" -> {
                        val end = prefs.getLong("end", 0L)
                        if (end > System.currentTimeMillis()) {
                            result.success(mapOf(
                                "end" to end,
                                "apps" to (prefs.getStringSet("apps", emptySet())?.toList() ?: emptyList<String>())
                            ))
                        } else result.success(null)
                    }
                    "status" -> {
                        val enabled = Settings.Secure.getString(
                            contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: ""
                        result.success(mapOf(
                            "accessibility" to (enabled.contains(packageName) && enabled.contains("BlockerService"))
                        ))
                    }
                    "openAccessibility" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
