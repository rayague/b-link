package com.rayague.b_link

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.time.LocalDate

/**
 * L'ajout rapide : une feuille B-Link posée par-dessus l'app en cours, puis
 * on revient exactement où l'on était. Ouverte par une suggestion, un texte
 * sélectionné, un partage, un raccourci, la tuile ou le widget.
 */
class QuickAddActivity : FlutterActivity() {
    private var found = Found()
    private var source = "shortcut"

    override fun onCreate(savedInstanceState: Bundle?) {
        read(intent)
        super.onCreate(savedInstanceState)
    }

    /** Point d'entrée Dart dédié (lib/main.dart) : seulement la feuille. */
    override fun getDartEntrypointFunctionName() = "quickAdd"

    override fun getBackgroundMode() = BackgroundMode.transparent

    private fun read(intent: Intent) {
        val today = LocalDate.now()
        when (intent.action) {
            Intent.ACTION_PROCESS_TEXT -> {
                source = "selection"
                found = BirthdayText.inSelection(intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString() ?: "", today)
            }
            Intent.ACTION_SEND -> {
                source = "share"
                found = card(intent, today) ?: BirthdayText.inSelection(intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: "", today)
            }
            else -> {
                source = intent.getStringExtra("source") ?: "shortcut"
                fun number(key: String) = intent.getIntExtra(key, 0).takeIf { it != 0 }
                found = Found(intent.getStringExtra("name"), number("month"), number("day"), number("year"), intent.getStringExtra("phone"), intent.getStringExtra("text") ?: "")
                number("notification")?.let { getSystemService(NotificationManager::class.java).cancel(it) }
            }
        }
    }

    /** Une fiche de contact partagée. */
    private fun card(intent: Intent, today: LocalDate): Found? {
        if (intent.type?.contains("vcard", ignoreCase = true) != true) return null
        @Suppress("DEPRECATION")
        val uri: Uri = intent.getParcelableExtra(Intent.EXTRA_STREAM) ?: return null
        if (uri.scheme != "content") return null
        return runCatching {
            contentResolver.openInputStream(uri)?.use { input ->
                val buffer = ByteArray(512 * 1024) // photo comprise : le début suffit
                var size = 0
                while (size < buffer.size) { val n = input.read(buffer, size, buffer.size - size); if (n < 0) break; size += n }
                VCard.read(String(buffer, 0, size), today)
            }
        }.getOrNull()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PresenceChannel.register(this, flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "b_link/quick_add").setMethodCallHandler { call, result ->
            when (call.method) {
                "read" -> result.success(mapOf(
                    "name" to found.name, "month" to found.month, "day" to found.day, "year" to found.year,
                    "phone" to found.phone, "text" to found.text, "source" to source))
                "close" -> { result.success(null); finish() }
                "openApp" -> { startActivity(MainActivity.route(this, call.arguments as? String)); result.success(null); finish() }
                else -> result.notImplemented()
            }
        }
    }

    override fun finish() {
        super.finish()
        // La feuille s'est déjà refermée elle-même.
        if (Build.VERSION.SDK_INT >= 34) overrideActivityTransition(OVERRIDE_TRANSITION_CLOSE, 0, 0)
        else @Suppress("DEPRECATION") overridePendingTransition(0, 0)
    }

    companion object {
        fun intent(context: Context, found: Found = Found(), source: String = "shortcut", notification: Int = 0): Intent =
            Intent(context, QuickAddActivity::class.java)
                .setAction("com.rayague.b_link.ADD")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_MULTIPLE_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
                .putExtra("name", found.name).putExtra("month", found.month ?: 0).putExtra("day", found.day ?: 0)
                .putExtra("year", found.year ?: 0).putExtra("phone", found.phone).putExtra("text", found.text.take(400))
                .putExtra("source", source).putExtra("notification", notification)
    }
}
