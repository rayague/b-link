package com.rayague.b_link

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds
import java.time.LocalDate

/**
 * Un contact vient d'être ajouté au carnet : B-Link propose de noter son
 * anniversaire. Android réveille l'app seulement quand le carnet change :
 * rien ne tourne en permanence.
 */
class NewContactWatcher : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        Thread {
            runCatching { look(applicationContext) }
            start(applicationContext) // une tâche « au changement » ne sert qu'une fois
            jobFinished(params, false)
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters) = false

    companion object {
        // Loin des numéros de WorkManager, qui partent de zéro.
        private const val JOB = 1_900_000_001
        private const val LAST = "last_contact"

        fun start(context: Context) {
            if (!Presence.isOn(context, Presence.CONTACTS) || !Presence.canReadContacts(context)) return
            val prefs = Presence.prefs(context)
            // Point de départ : les contacts déjà là ne sont pas « nouveaux ».
            if (!prefs.contains(LAST)) runCatching { prefs.edit().putLong(LAST, newestId(context)).apply() }
            val job = JobInfo.Builder(JOB, ComponentName(context, NewContactWatcher::class.java))
                .addTriggerContentUri(JobInfo.TriggerContentUri(ContactsContract.Contacts.CONTENT_URI, JobInfo.TriggerContentUri.FLAG_NOTIFY_FOR_DESCENDANTS))
                .setTriggerContentUpdateDelay(2_500)
                .setTriggerContentMaxDelay(30_000)
                .build()
            runCatching { context.getSystemService(JobScheduler::class.java).schedule(job) }
        }

        fun stop(context: Context) {
            context.getSystemService(JobScheduler::class.java).cancel(JOB)
            Presence.prefs(context).edit().remove(LAST).apply()
        }

        private fun newestId(context: Context): Long =
            context.contentResolver.query(
                ContactsContract.Contacts.CONTENT_URI, arrayOf(ContactsContract.Contacts._ID), null, null,
                "${ContactsContract.Contacts._ID} DESC"
            )?.use { if (it.moveToFirst()) it.getLong(0) else 0L } ?: 0L

        private fun look(context: Context) {
            if (!Presence.isOn(context, Presence.CONTACTS) || !Presence.canReadContacts(context)) return
            val prefs = Presence.prefs(context)
            val last = prefs.getLong(LAST, Long.MAX_VALUE)
            val fresh = mutableListOf<Pair<Long, String>>()
            context.contentResolver.query(
                ContactsContract.Contacts.CONTENT_URI,
                arrayOf(ContactsContract.Contacts._ID, ContactsContract.Contacts.DISPLAY_NAME_PRIMARY),
                "${ContactsContract.Contacts._ID} > ?", arrayOf("$last"), "${ContactsContract.Contacts._ID} ASC"
            )?.use { while (it.moveToNext()) fresh += it.getLong(0) to (it.getString(1) ?: "") }
            if (fresh.isEmpty()) return
            prefs.edit().putLong(LAST, fresh.last().first).apply()
            // Un numéro sans nom, une entreprise mal nommée : on n'insiste pas.
            val people = fresh.filter { (_, name) -> name.count(Char::isLetter) >= 2 && !Presence.isKnown(context, name) }
            if (people.size > 3) return Presence.suggestImport(context, people.size)
            for ((id, name) in people) Presence.suggest(context, details(context, id, name), "contacts", fromContacts = true)
        }

        private fun details(context: Context, id: Long, name: String): Found {
            var found = Found(name = name.trim())
            context.contentResolver.query(
                ContactsContract.Data.CONTENT_URI,
                arrayOf(ContactsContract.Data.MIMETYPE, ContactsContract.Data.DATA1, ContactsContract.Data.DATA2),
                "${ContactsContract.Data.CONTACT_ID} = ?", arrayOf("$id"), null
            )?.use {
                while (it.moveToNext()) {
                    val value = it.getString(1) ?: continue
                    when (it.getString(0)) {
                        CommonDataKinds.Phone.CONTENT_ITEM_TYPE -> if (found.phone == null) found = found.copy(phone = value)
                        CommonDataKinds.Event.CONTENT_ITEM_TYPE -> if (it.getInt(2) == CommonDataKinds.Event.TYPE_BIRTHDAY) {
                            // Même format que l'anniversaire d'une fiche partagée.
                            VCard.read("FN:x\nBDAY:$value", LocalDate.now())?.takeIf { b -> b.hasDate }
                                ?.let { b -> found = found.copy(month = b.month, day = b.day, year = b.year) }
                        }
                    }
                }
            }
            return found
        }
    }
}

/** Après un redémarrage ou une mise à jour, Android oublie cette surveillance. */
class PresenceBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) NewContactWatcher.start(context)
    }
}
