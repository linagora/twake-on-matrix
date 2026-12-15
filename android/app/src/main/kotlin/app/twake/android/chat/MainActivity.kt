package app.twake.android.chat

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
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
        // Reopened from Recents, a task started by a share gets that share
        // again: drop it before the sharing plugin reads it.
        if (isShare(intent) && isFromRecents(intent)) {
            intent = Intent(Intent.ACTION_MAIN).setClass(this, MainActivity::class.java)
        }
        super.onCreate(savedInstanceState)
        // Only the ringing call shows over the lock screen, never the chats.
        showWhenLocked(false)
        // A recreated activity gets the same intent again: not a new share.
        if (savedInstanceState == null) rememberShareTarget(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        rememberShareTarget(intent)
    }

    // The chat the user picked in the system share sheet: the id of the shortcut
    // that started each share not read by Dart yet, null when none.
    private fun rememberShareTarget(intent: Intent?) {
        if (intent != null && isShare(intent) && !isFromRecents(intent)) {
            pendingShareTargetIds.add(intent.getStringExtra(Intent.EXTRA_SHORTCUT_ID))
        }
    }

    private fun isShare(intent: Intent?) =
        intent?.action == Intent.ACTION_SEND || intent?.action == Intent.ACTION_SEND_MULTIPLE

    private fun isFromRecents(intent: Intent) =
        intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0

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
                "publish" -> result.success(publishShareTargets(call.arguments as List<*>))
                "clear" -> {
                    removeShareShortcuts(ownShortcutIds())
                    result.success(null)
                }
                "takeShareTargetId" -> result.success(takeShareTargetId())
                else -> result.notImplemented()
            }
        }
    }

    private fun takeShareTargetId(): String? {
        if (sharesToSkip > 0) {
            sharesToSkip--
            pendingShareTargetIds.clear()
            return null
        }
        val single = pendingShareTargetIds.singleOrNull()
        if (pendingShareTargetIds.size > 1) sharesToSkip = pendingShareTargetIds.size - 1
        pendingShareTargetIds.clear()
        return single
    }

    // The ids of the shortcuts of the app, dynamic and cached by the system.
    private fun ownShortcutIds(): List<String> =
        ShortcutManagerCompat.getShortcuts(
            this,
            ShortcutManagerCompat.FLAG_MATCH_DYNAMIC or ShortcutManagerCompat.FLAG_MATCH_CACHED
        ).map { it.id }

    // Long-lived shortcuts stay cached after a plain removal of the dynamic
    // ones: only this removes them for good.
    private fun removeShareShortcuts(ids: List<String>) {
        if (ids.isNotEmpty()) ShortcutManagerCompat.removeLongLivedShortcuts(this, ids)
    }

    // Each target is a map of id, name and avatarPath (a file, or null).
    // False when the system refused one: the others are kept, Dart tries again.
    private fun publishShareTargets(targets: List<*>): Boolean {
        val ids = targets.map { (it as Map<*, *>)["id"] as String }
        removeShareShortcuts(ownShortcutIds().filter { it !in ids })
        var accepted = true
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
                // Long-press on the launcher icon: opens the room on its account.
                .setIntent(Intent(Intent.ACTION_VIEW, shortcutLink(map["id"] as String), this, MainActivity::class.java))
                .setIcon(icon)
                .addCapabilityBinding("actions.intent.SEND_MESSAGE")
                .build()
            if (!ShortcutManagerCompat.pushDynamicShortcut(this, shortcut)) accepted = false
        }
        return accepted
    }

    // Read by shortcutLinkTargetId in share_targets.dart. The id of a shortcut
    // is "<roomId> <userId>".
    private fun shortcutLink(shortcutId: String): Uri =
        Uri.parse("twake.chat://shareTarget?id=" + Uri.encode(shortcutId))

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
        private val pendingShareTargetIds = mutableListOf<String?>()
        private var sharesToSkip = 0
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
