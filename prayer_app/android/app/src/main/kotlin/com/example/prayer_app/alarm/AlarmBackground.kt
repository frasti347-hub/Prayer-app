package com.example.prayer_app.alarm

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** A short-lived Dart engine for offline schedule renewal and one immediate upload attempt.
 * Failed outcomes remain local for manual Retry. They are never loaded by this runner. */
object AlarmBackground {
    private data class Work(val ids: List<Long>, val renew: Boolean, val done: () -> Unit)
    private val queue = ArrayDeque<Work>()
    private val handler = Handler(Looper.getMainLooper())
    private var running = false
    fun run(context: Context, ids: List<Long>, renew: Boolean, done: () -> Unit = {}) {
        if (!AlarmStore.unlocked(context)) { handler.post(done); return }
        handler.post { queue.add(Work(ids, renew, done)); start(context.applicationContext) }
    }
    private fun start(context: Context) {
        if (running || queue.isEmpty()) return
        running = true
        val work = queue.removeFirst()
        var engine: FlutterEngine? = null
        var finished = false
        lateinit var timeout: Runnable
        fun finish() {
            if (finished) return
            finished = true; handler.removeCallbacks(timeout)
            engine?.destroy(); engine = null; running = false
            work.done(); start(context)
        }
        timeout = Runnable { finish() }
        handler.postDelayed(timeout, 45_000)
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(context); loader.ensureInitializationComplete(context, null)
            val instance = FlutterEngine(context)
            engine = instance
            AlarmBridge.install(context, instance, null)
            val channel = MethodChannel(instance.dartExecutor.binaryMessenger, "prayer_app/alarm_background")
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "ready" -> {
                        result.success(null)
                        channel.invokeMethod("run", mapOf("ids" to work.ids, "renew" to work.renew))
                    }
                    "completed" -> { result.success(null); handler.post { finish() } }
                    else -> result.notImplemented()
                }
            }
            instance.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "alarmBackgroundMain"))
        } catch (_: Exception) { finish() }
    }
}
