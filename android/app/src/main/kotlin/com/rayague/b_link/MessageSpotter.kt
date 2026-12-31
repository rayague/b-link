package com.rayague.b_link

import android.app.Notification
import android.app.Person
import android.os.Build
import android.os.Bundle
import android.os.Parcelable
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.time.LocalDate

/**
 * Repère « anniversaire » dans les notifications de messagerie (WhatsApp,
 * SMS, Messenger…) et propose d'enregistrer la date.
 *
 * Android ne la laisse tourner que si la personne l'a autorisée dans les
 * réglages du téléphone, et elle ne regarde rien tant que l'option n'est pas
 * aussi activée dans B-Link. Un message sans anniversaire est oublié
 * aussitôt ; aucun n'est enregistré ni envoyé.
 */
class MessageSpotter : NotificationListenerService() {
    /** Derniers messages déjà regardés : une conversation est renotifiée en entier. */
    private val done = object : LinkedHashSet<Int>() {
        override fun add(element: Int): Boolean {
            if (size > 300) remove(first())
            return super.add(element)
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        try {
            if (sbn == null || sbn.packageName == packageName || !Presence.isOn(this, Presence.MESSAGES)) return
            val n = sbn.notification ?: return
            if (n.flags and (Notification.FLAG_GROUP_SUMMARY or Notification.FLAG_ONGOING_EVENT) != 0) return
            for ((text, sender) in messages(n)) {
                if (!done.add((text + '|' + sender).hashCode())) continue
                val found = BirthdayText.inMessage(text, sender, LocalDate.now()) ?: continue
                Presence.suggest(this, found, sbn.packageName + '|' + (sender ?: ""))
            }
        } catch (_: Exception) {
            // Une notification mal formée ne doit jamais faire tomber l'app.
        }
    }

    /** Texte et auteur. Seules les notifications de conversation comptent. */
    private fun messages(n: Notification): List<Pair<String, String?>> {
        val extras = n.extras ?: return emptyList()
        @Suppress("DEPRECATION")
        val chat: Array<Parcelable>? = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        if (!chat.isNullOrEmpty()) {
            return chat.takeLast(4).mapNotNull { p ->
                val m = p as? Bundle ?: return@mapNotNull null
                val text = m.getCharSequence("text")?.toString() ?: return@mapNotNull null
                // Sans auteur : c'est la réponse de la personne elle-même.
                val sender = author(m) ?: return@mapNotNull null
                text to sender
            }
        }
        if (n.category != Notification.CATEGORY_MESSAGE) return emptyList()
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: extras.getCharSequence(Notification.EXTRA_TEXT))
            ?.toString() ?: return emptyList()
        return listOf(text to extras.getCharSequence(Notification.EXTRA_TITLE)?.toString())
    }

    private fun author(m: Bundle): String? {
        if (Build.VERSION.SDK_INT >= 28) {
            @Suppress("DEPRECATION")
            (m.getParcelable<Parcelable>("sender_person") as? Person)?.name?.let { return it.toString() }
        }
        return m.getCharSequence("sender")?.toString()
    }
}
