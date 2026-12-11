package app.twake.android.chat

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.core.app.Person
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import androidx.multidex.MultiDex

class MainActivity : FlutterActivity() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        MultiDex.install(this)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Only the ringing call shows over the lock screen, never the chats.
        showWhenLocked(false)
        rememberShareTarget(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        rememberShareTarget(intent)
    }

    // The chat the user picked in the system share sheet, if any: the id of the
    // shortcut that started this share, read once by Dart.
    private fun rememberShareTarget(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND || intent?.action == Intent.ACTION_SEND_MULTIPLE) {
            pendingShareTargetId = intent.getStringExtra(Intent.EXTRA_SHORTCUT_ID)
        }
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        return provideEngine(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        // The plugins were registered when provideEngine made the engine.
        callScreenChannel(flutterEngine).setMethodCallHandler { call, result ->
            when (call.method) {
                "showWhenLocked" -> {
                    showWhenLocked(call.arguments == true)
                    result.success(null)
                }
                "unlock" -> unlock { result.success(it) }
                "canUseFullScreenIntent" -> result.success(canUseFullScreenIntent())
                else -> result.notImplemented()
            }
        }
        shareTargetsChannel(flutterEngine).setMethodCallHandler { call, result ->
            when (call.method) {
                "publish" -> {
                    publishShareTargets(call.arguments as List<*>)
                    result.success(null)
                }
                "clear" -> {
                    ShortcutManagerCompat.removeAllDynamicShortcuts(this)
                    result.success(null)
                }
                "takeShareTargetId" -> {
                    result.success(pendingShareTargetId)
                    pendingShareTargetId = null
                }
                else -> result.notImplemented()
            }
        }
    }

    // Each target is a map of id, name and avatarPath (a file, or null).
    private fun publishShareTargets(targets: List<*>) {
        val ids = targets.map { (it as Map<*, *>)["id"] as String }
        ShortcutManagerCompat.getDynamicShortcuts(this)
            .map { it.id }
            .filter { it !in ids }
            .takeIf { it.isNotEmpty() }
            ?.let { ShortcutManagerCompat.removeDynamicShortcuts(this, it) }
        targets.forEachIndexed { rank, target ->
            val map = target as Map<*, *>
            val name = map["name"] as String
            val bitmap = (map["avatarPath"] as String?)?.let { BitmapFactory.decodeFile(it) }
            val icon = if (bitmap != null) IconCompat.createWithBitmap(bitmap)
                else IconCompat.createWithResource(this, applicationInfo.icon)
            val shortcut = ShortcutInfoCompat.Builder(this, map["id"] as String)
                .setShortLabel(name)
                .setLongLived(true)
                .setRank(rank)
                .setPerson(Person.Builder().setName(name).build())
                .setCategories(setOf(SHARE_TARGET_CATEGORY))
                .setIntent(Intent(Intent.ACTION_VIEW, null, this, MainActivity::class.java))
                .setIcon(icon)
                .addCapabilityBinding("actions.intent.SEND_MESSAGE")
                .build()
            ShortcutManagerCompat.pushDynamicShortcut(this, shortcut)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        callScreenChannel(flutterEngine).setMethodCallHandler(null)
        shareTargetsChannel(flutterEngine).setMethodCallHandler(null)
    }

    private fun showWhenLocked(show: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(show)
            setTurnScreenOn(show)
            return
        }
        @Suppress("DEPRECATION")
        val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
        if (show) window.addFlags(flags) else window.clearFlags(flags)
    }

    private fun unlock(done: (Boolean) -> Unit) {
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!keyguard.isKeyguardLocked || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            done(!keyguard.isKeyguardLocked)
            return
        }
        keyguard.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
            override fun onDismissSucceeded() = done(true)
            override fun onDismissCancelled() = done(false)
            override fun onDismissError() = done(false)
        })
    }

    private fun canUseFullScreenIntent(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        val notifications = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return notifications.canUseFullScreenIntent()
    }

    companion object {
        const val SHARE_TARGET_CATEGORY = "app.twake.android.chat.sharing.CATEGORY_SHARE_TARGET"
        private var pendingShareTargetId: String? = null
        var engine: FlutterEngine? = null
        fun provideEngine(context: Context): FlutterEngine {
            val eng = engine ?: FlutterEngine(context, emptyArray(), true, false)
            engine = eng
            return eng
        }

        private fun shareTargetsChannel(engine: FlutterEngine) =
            MethodChannel(engine.dartExecutor.binaryMessenger, "twake.chat/share_targets")

        private fun callScreenChannel(engine: FlutterEngine) =
            MethodChannel(engine.dartExecutor.binaryMessenger, "app.twake.android.chat/call_screen")
    }
}
