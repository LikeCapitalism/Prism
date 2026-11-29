package de.prism.prism

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "prism/app_icon")
            .setMethodCallHandler { call, result ->
                if (call.method != "set") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val name = call.argument<String>("name")
                setLauncherIcon(if (name == null) "IconDefault" else "Icon_$name")
                result.success(null)
            }
    }

    private fun setLauncherIcon(target: String) {
        val base = MainActivity::class.java.name.substringBeforeLast('.')
        val pm = packageManager
        val aliases = pm.getPackageInfo(packageName, PackageManager.GET_ACTIVITIES or PackageManager.MATCH_DISABLED_COMPONENTS)
            .activities.orEmpty()
            .map { it.name }
            .filter { it.startsWith("$base.Icon") }
        val wanted = "$base.$target"
        if (wanted !in aliases) return
        val current = aliases.firstOrNull {
            pm.getComponentEnabledSetting(ComponentName(this, it)).let { state ->
                state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                    (state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && it.endsWith(".IconDefault"))
            }
        }
        if (current == wanted) return
        pm.setComponentEnabledSetting(
            ComponentName(this, wanted),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )
        for (alias in aliases) {
            if (alias == wanted) continue
            pm.setComponentEnabledSetting(
                ComponentName(this, alias),
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }
}
