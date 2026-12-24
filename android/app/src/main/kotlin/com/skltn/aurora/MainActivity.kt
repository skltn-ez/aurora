package com.skltn.aurora

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        UpdatesChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        CalendarChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        StepsChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        RingerChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        ComputerChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        OnlineChannel().register(flutterEngine.dartExecutor.binaryMessenger)
    }

    // The "Show code" notification opens Aurora at Settings > Use on your
    // computer. A cold start uses the route here; an already running app gets
    // it through onNewIntent below.
    override fun getInitialRoute(): String? {
        return intent?.getStringExtra(EXTRA_ROUTE) ?: super.getInitialRoute()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = intent.getStringExtra(EXTRA_ROUTE) ?: return
        // Once only: the same intent must not open the page again later.
        intent.removeExtra(EXTRA_ROUTE)
        flutterEngine?.navigationChannel?.pushRouteInformation(route)
    }

    companion object {
        const val ACTION_OPEN_CODE = "com.skltn.aurora.OPEN_CODE"
        const val EXTRA_ROUTE = "com.skltn.aurora.route"
    }
}
