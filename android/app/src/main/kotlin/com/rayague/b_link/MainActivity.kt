package com.rayague.b_link

import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var routes: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PresenceChannel.register(this, flutterEngine)
        // Écran demandé par un raccourci ou une notification native.
        routes = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "b_link/route").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") result.success(take(intent)) else result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        take(intent)?.let { routes?.invokeMethod("open", it) }
    }

    override fun onResume() {
        super.onResume()
        // Autorisation accordée depuis : la surveillance du carnet reprend.
        NewContactWatcher.start(applicationContext)
    }

    /** À consommer une seule fois. */
    private fun take(intent: Intent?): String? =
        intent?.getStringExtra(ROUTE)?.also { intent.removeExtra(ROUTE) }

    companion object {
        private const val ROUTE = "b_link_route"

        fun route(context: Context, route: String?): Intent =
            Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra(ROUTE, route)
    }
}
