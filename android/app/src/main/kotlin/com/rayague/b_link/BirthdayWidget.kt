package com.rayague.b_link

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import org.json.JSONObject

/**
 * Widget « Prochains anniversaires ».
 *
 * Lit les données déposées par l'app (home_widget_service.dart) et calcule
 * les jours restants. Il se redessine à chaque changement dans l'app et
 * juste après minuit.
 */
class BirthdayWidget : AppWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_NEW_DAY, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED ->
                refresh(context)
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { draw(context, manager, it) }
        scheduleNextDay(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) = draw(context, manager, id)

    override fun onDisabled(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(newDayIntent(context))
    }

    companion object {
        private const val ACTION_NEW_DAY = "com.rayague.b_link.WIDGET_NEW_DAY"

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, BirthdayWidget::class.java))
            if (ids.isEmpty()) return
            ids.forEach { draw(context, manager, it) }
            scheduleNextDay(context)
        }

        private fun newDayIntent(context: Context) = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, BirthdayWidget::class.java).setAction(ACTION_NEW_DAY),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        /** Alarme inexacte, sans réveiller l'appareil : aucun coût visible. */
        private fun scheduleNextDay(context: Context) {
            val at = LocalDate.now().plusDays(1).atTime(0, 1)
                .atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
            context.getSystemService(AlarmManager::class.java)
                ?.set(AlarmManager.RTC, at, newDayIntent(context))
        }

        private fun load(context: Context): Pair<Boolean, List<Person>> {
            val raw = context
                .getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.home_widget_data", null)
                ?: return Presence.french(context) to emptyList()
            return runCatching {
                val json = JSONObject(raw)
                val people = json.getJSONArray("people")
                (json.optString("lang") == "fr") to List(people.length()) { i ->
                    val p = people.getJSONObject(i)
                    Person(
                        p.getString("n"), p.getInt("m"), p.getInt("d"),
                        if (p.has("y")) p.getInt("y") else null
                    )
                }
            }.getOrDefault(Presence.french(context) to emptyList())
        }

        private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
            val (fr, people) = load(context)
            val options = manager.getAppWidgetOptions(id)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val rows = when {
                height >= 200 -> 3
                height >= 150 -> 2
                height >= 105 -> 1
                else -> 0
            }
            val next = UpcomingBirthdays.next(people, LocalDate.now(), 1 + rows)
            val views = RemoteViews(context.packageName, R.layout.birthday_widget)

            val first = next.firstOrNull()
            views.setViewVisibility(R.id.widget_content, if (first == null) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.widget_empty, if (first == null) View.VISIBLE else View.GONE)
            if (first == null) {
                views.setTextViewText(
                    R.id.widget_empty,
                    if (fr) "Ajoutez vos proches\npour voir leurs anniversaires ici"
                    else "Add your loved ones\nto see their birthdays here"
                )
            } else {
                val today = first.days == 0
                views.setTextViewText(R.id.widget_days, if (today) "🎂" else "${first.days}")
                views.setTextViewText(
                    R.id.widget_days_label,
                    when {
                        today -> if (fr) "aujourd'hui" else "today"
                        first.days == 1 -> if (fr) "jour" else "day"
                        else -> if (fr) "jours" else "days"
                    }
                )
                views.setTextViewText(R.id.widget_name, first.name)
                views.setTextViewText(R.id.widget_detail, detail(first, fr))
            }

            views.removeAllViews(R.id.widget_rows)
            next.drop(1).forEach { p ->
                val row = RemoteViews(context.packageName, R.layout.birthday_widget_row)
                row.setTextViewText(R.id.row_name, p.name)
                row.setTextViewText(R.id.row_days, countdown(p.days, fr))
                views.addView(R.id.widget_rows, row)
            }
            views.setViewVisibility(R.id.widget_rows, if (next.size > 1) View.VISIBLE else View.GONE)

            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (open != null) {
                views.setOnClickPendingIntent(
                    R.id.widget_root,
                    PendingIntent.getActivity(
                        context, 1, open,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                )
            }
            views.setOnClickPendingIntent(
                R.id.widget_add,
                PendingIntent.getActivity(
                    context, 2, QuickAddActivity.intent(context),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )
            manager.updateAppWidget(id, views)
        }

        private fun detail(p: Upcoming, fr: Boolean): String {
            val locale = if (fr) Locale.FRENCH else Locale.ENGLISH
            val date = p.date.format(DateTimeFormatter.ofPattern(if (fr) "d MMMM" else "MMMM d", locale))
            val age = p.age?.let { if (fr) " · $it ans" else " · turns $it" } ?: ""
            return date + age
        }

        private fun countdown(days: Int, fr: Boolean) = when (days) {
            0 -> if (fr) "Aujourd'hui" else "Today"
            1 -> if (fr) "Demain" else "Tomorrow"
            else -> if (fr) "$days j" else "${days}d"
        }
    }
}
