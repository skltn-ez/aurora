package com.skltn.aurora

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        UpdatesChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        CalendarChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        StepsChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        RingerChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
    }

}
