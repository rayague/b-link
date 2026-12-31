package com.rayague.b_link

import java.time.LocalDate
import java.time.MonthDay
import java.time.temporal.ChronoUnit

/** Un proche, tel que l'app le dépose pour le widget. */
data class Person(val name: String, val month: Int, val day: Int, val year: Int?)

/** Son prochain anniversaire. */
data class Upcoming(val name: String, val date: LocalDate, val days: Int, val age: Int?)

/**
 * Prochains anniversaires, calculés le jour même (sans Android : testable).
 * Même règle que lib/utils/birthday.dart : un 29 février est fêté le 28
 * les années non bissextiles.
 */
object UpcomingBirthdays {
    fun next(people: List<Person>, today: LocalDate, limit: Int): List<Upcoming> =
        people.mapNotNull { of(it, today) }
            .sortedWith(compareBy({ it.days }, { it.name.lowercase() }))
            .take(limit)

    private fun of(p: Person, today: LocalDate): Upcoming? {
        val birthday = runCatching { MonthDay.of(p.month, p.day) }.getOrNull() ?: return null
        var date = birthday.atYear(today.year) // 29/02 -> 28/02 si besoin
        if (date.isBefore(today)) date = birthday.atYear(today.year + 1)
        val age = p.year?.let { date.year - it }?.takeIf { it in 1..129 }
        return Upcoming(p.name, date, ChronoUnit.DAYS.between(today, date).toInt(), age)
    }
}
