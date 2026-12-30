package com.rayague.b_link

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.provider.Settings
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import org.json.JSONObject

/**
 * B-Link partout dans le téléphone : réglages, mémoire de ce qui a déjà été
 * proposé, et notification « Ajouter l'anniversaire de… ».
 *
 * Tout reste sur l'appareil. On ne garde jamais un message : seulement les
 * noms déjà proposés, pour ne pas insister.
 */
object Presence {
    /** Repérer les anniversaires dans les messages reçus (accord explicite). */
    const val MESSAGES = "messages"

    /** Proposer quand un contact est ajouté au carnet. */
    const val CONTACTS = "contacts"

    private const val CHANNEL = "suggestions"
    private const val DAY = 24 * 60 * 60 * 1000L
    private const val MAX_PER_DAY = 5

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences("b_link_presence", Context.MODE_PRIVATE)

    fun isOn(context: Context, what: String) = prefs(context).getBoolean(what, false)

    fun set(context: Context, what: String, on: Boolean) {
        prefs(context).edit().putBoolean(what, on).apply()
        if (what == CONTACTS) if (on) NewContactWatcher.start(context) else NewContactWatcher.stop(context)
    }

    fun canReadNotifications(context: Context): Boolean {
        val me = ComponentName(context, MessageSpotter::class.java)
        return Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
            ?.split(':')?.any { ComponentName.unflattenFromString(it) == me } == true
    }

    fun canReadContacts(context: Context) =
        context.checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED

    // ---------- Langue et proches déjà enregistrés ----------

    private fun appPrefs(context: Context) =
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    fun french(context: Context): Boolean =
        (appPrefs(context).getString("flutter.locale_code", null) ?: Locale.getDefault().language).startsWith("fr")

    /** Textes dans la langue choisie dans l'app, pas celle du téléphone. */
    fun localized(context: Context): Context = context.createConfigurationContext(
        Configuration(context.resources.configuration).apply {
            setLocale(if (french(context)) Locale.FRENCH else Locale.ENGLISH)
        })

    private fun words(name: String) = BirthdayText.fold(name).trim().split(Regex("[^\\p{L}\\d]+")).filter { it.isNotEmpty() }

    /** Déjà dans B-Link ? « Léa » reconnaît « Léa Dossou », et l'inverse. */
    fun isKnown(context: Context, name: String): Boolean {
        val a = words(name).ifEmpty { return false }
        val raw = appPrefs(context).getString("flutter.home_widget_data", null) ?: return false
        return runCatching {
            val people = JSONObject(raw).getJSONArray("people")
            (0 until people.length()).any { i ->
                val b = words(people.getJSONObject(i).getString("n"))
                b.isNotEmpty() && (a == b || (a.size == 1 || b.size == 1) && a.first() == b.first())
            }
        }.getOrDefault(false)
    }

    // ---------- Suggestion ----------

    /** Même personne ? (« ? » si on ne sait pas de qui il s'agit.) */
    private fun keyOf(found: Found, source: String) = (found.name ?: found.phone ?: "?$source").let { words(it).joinToString(" ") }

    /**
     * Propose d'ajouter [found]. Une personne n'est proposée qu'une fois
     * tous les deux mois, jamais si elle est déjà là ou a été écartée.
     */
    @Synchronized
    fun suggest(context: Context, found: Found, source: String, fromContacts: Boolean = false) {
        if (found.name != null && isKnown(context, found.name)) return
        val prefs = prefs(context)
        val key = keyOf(found, source)
        val now = System.currentTimeMillis()
        if (key in (prefs.getStringSet("muted", null) ?: emptySet())) return
        val seen = runCatching { JSONObject(prefs.getString("seen", "{}")!!) }.getOrDefault(JSONObject())
        // Une date enfin connue mérite une seconde proposition.
        val stamp = if (found.hasDate) "$key|date" else key
        if (now - seen.optLong(stamp) < 60 * DAY) return
        val today = seen.keys().asSequence().count { now - seen.optLong(it) < DAY }
        if (today >= MAX_PER_DAY && !fromContacts) return
        for (old in seen.keys().asSequence().filter { now - seen.optLong(it) > 60 * DAY }.toList()) seen.remove(old)
        seen.put(stamp, now)
        prefs.edit().putString("seen", seen.toString()).apply()
        notify(context, found, source, key, fromContacts)
    }

    fun mute(context: Context, key: String) {
        val prefs = prefs(context)
        prefs.edit().putStringSet("muted", (prefs.getStringSet("muted", null) ?: emptySet()) + key).apply()
    }

    /** Déconnexion : plus rien n'est lu ni gardé. */
    fun reset(context: Context) {
        NewContactWatcher.stop(context)
        prefs(context).edit().clear().apply()
    }

    private fun dateLabel(found: Found, fr: Boolean): String {
        val date = LocalDate.of(2000, found.month!!, found.day!!)
        return date.format(DateTimeFormatter.ofPattern(if (fr) "d MMMM" else "MMMM d", if (fr) Locale.FRENCH else Locale.ENGLISH))
    }

    private fun channel(context: Context, res: Context): NotificationManager {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, res.getString(R.string.suggest_channel), NotificationManager.IMPORTANCE_HIGH)
                    .apply { description = res.getString(R.string.suggest_channel_desc) })
        }
        return manager
    }

    private fun builder(context: Context) = (
        if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
        else @Suppress("DEPRECATION") Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
    ).setSmallIcon(R.drawable.ic_notification)
        .setColor(context.getColor(R.color.notification))
        .setAutoCancel(true)
        .setCategory(Notification.CATEGORY_RECOMMENDATION)
        .setVisibility(Notification.VISIBILITY_PRIVATE) // rien sur l'écran verrouillé
        .apply { if (Build.VERSION.SDK_INT >= 26) setTimeoutAfter(2 * DAY) }

    private fun notify(context: Context, found: Found, source: String, key: String, fromContacts: Boolean) {
        val res = localized(context)
        val fr = french(context)
        val id = 0x5B000000 or (key.hashCode() and 0xFFFFFF)
        val name = found.name
        val title = when {
            name == null && found.hasDate -> res.getString(R.string.suggest_unknown_date, dateLabel(found, fr))
            name == null -> res.getString(R.string.suggest_unknown)
            found.hasDate -> res.getString(R.string.suggest_date, name, dateLabel(found, fr))
            else -> res.getString(R.string.suggest_ask, name)
        }.let {
            // « de Léa », mais « d'Awa ».
            if (fr && name != null && BirthdayText.fold(name).firstOrNull()?.let { c -> c in "aeiou" } == true) it.replaceFirst("de $name", "d'$name") else it
        }
        val quote = found.text.replace(Regex("\\s+"), " ").let { if (it.length > 110) it.take(108) + "…" else it }
        val body = when {
            fromContacts -> res.getString(R.string.suggest_contact_body)
            else -> res.getString(R.string.suggest_message_body, quote)
        }
        val open = PendingIntent.getActivity(
            context, id, QuickAddActivity.intent(context, found, if (fromContacts) "contact" else "message", id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val not = PendingIntent.getBroadcast(
            context, id, Intent(context, MuteReceiver::class.java).putExtra("key", key).putExtra("id", id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val n = builder(context).setContentTitle(title).setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(open)
            .addAction(Notification.Action.Builder(0, res.getString(R.string.suggest_add), open).build())
            .addAction(Notification.Action.Builder(0, res.getString(R.string.suggest_no), not).build())
            .build()
        runCatching { channel(context, res).notify(id, n) }
    }

    /** Beaucoup de contacts d'un coup (nouveau téléphone) : une seule notification. */
    fun suggestImport(context: Context, count: Int) {
        val res = localized(context)
        val open = PendingIntent.getActivity(
            context, 7, MainActivity.route(context, "/import"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val body = res.getString(R.string.suggest_many_body)
        val n = builder(context).setContentTitle(res.getString(R.string.suggest_many, count)).setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body)).setContentIntent(open).build()
        runCatching { channel(context, res).notify(0x5A000001, n) }
    }
}

/** « Pas cette personne » : on ne la proposera plus. */
class MuteReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        intent.getStringExtra("key")?.let { Presence.mute(context, it) }
        context.getSystemService(NotificationManager::class.java).cancel(intent.getIntExtra("id", 0))
    }
}
