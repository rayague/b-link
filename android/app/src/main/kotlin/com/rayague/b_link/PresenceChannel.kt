package com.rayague.b_link

import android.app.Activity
import android.app.StatusBarManager
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Ce que l'app Flutter peut demander (lib/services/presence_service.dart). */
object PresenceChannel {
    fun register(activity: Activity, engine: FlutterEngine) {
        val messenger = engine.dartExecutor.binaryMessenger
        // Voir lib/services/home_widget_service.dart.
        MethodChannel(messenger, "b_link/home_widget").setMethodCallHandler { call, result ->
            if (call.method == "refresh") {
                BirthdayWidget.refresh(activity.applicationContext)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(messenger, "b_link/presence").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(mapOf(
                    "messages" to Presence.isOn(activity, Presence.MESSAGES),
                    "contacts" to Presence.isOn(activity, Presence.CONTACTS),
                    "canReadNotifications" to Presence.canReadNotifications(activity),
                    "canReadContacts" to Presence.canReadContacts(activity),
                    "canAddTile" to (Build.VERSION.SDK_INT >= 33),
                    "canPinWidget" to (Build.VERSION.SDK_INT >= 26 && AppWidgetManager.getInstance(activity)?.isRequestPinAppWidgetSupported == true),
                    "restricted" to (Build.VERSION.SDK_INT >= 33)))
                "set" -> {
                    Presence.set(activity.applicationContext, call.argument<String>("what")!!, call.argument<Boolean>("on")!!)
                    result.success(null)
                }
                "reset" -> { Presence.reset(activity.applicationContext); result.success(null) }
                "openNotificationAccess" -> result.success(open(activity, notificationAccess(activity)) || open(activity, Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)))
                "openAppInfo" -> result.success(open(activity, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))))
                "addTile" -> addTile(activity, result)
                "pinWidget" -> result.success(Build.VERSION.SDK_INT >= 26 && AppWidgetManager.getInstance(activity)
                    .requestPinAppWidget(ComponentName(activity, BirthdayWidget::class.java), null, null))
                else -> result.notImplemented()
            }
        }
    }

    /** Directement la page de B-Link quand Android le permet. */
    private fun notificationAccess(activity: Activity): Intent =
        if (Build.VERSION.SDK_INT >= 30) Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
            .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, ComponentName(activity, MessageSpotter::class.java).flattenToString())
        else Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)

    private fun open(activity: Activity, intent: Intent) = runCatching { activity.startActivity(intent) }.isSuccess

    private fun addTile(activity: Activity, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33) return result.success(false)
        runCatching {
            activity.getSystemService(StatusBarManager::class.java).requestAddTileService(
                ComponentName(activity, QuickAddTile::class.java), Presence.localized(activity).getString(R.string.add_birthday),
                Icon.createWithResource(activity, R.drawable.ic_notification), activity.mainExecutor
            ) { code ->
                result.success(code == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED || code == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED)
            }
        }.onFailure { result.success(false) }
    }
}
