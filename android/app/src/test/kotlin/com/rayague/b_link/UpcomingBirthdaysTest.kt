package com.rayague.b_link

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UpcomingBirthdaysTest {
    private val today = LocalDate.of(2026, 12, 30)

    @Test
    fun `sorted by distance, across the new year`() {
        val next = UpcomingBirthdays.next(
            listOf(
                Person("Hugo", 1, 2, 1990), Person("Léa", 12, 30, 2000),
                Person("Zoé", 12, 29, null), Person("Noah", 12, 31, 2025)
            ), today, 3
        )
        assertEquals(listOf("Léa", "Noah", "Hugo"), next.map { it.name })
        assertEquals(listOf(0, 1, 3), next.map { it.days })
        assertEquals(listOf(26, 1, 37), next.map { it.age })
    }

    @Test
    fun `29 february falls on the 28th in a common year`() {
        val p = UpcomingBirthdays.next(listOf(Person("Bix", 2, 29, 2004)), today, 1).single()
        assertEquals(LocalDate.of(2027, 2, 28), p.date)
    }

    @Test
    fun `unknown year has no age, invalid dates are skipped`() {
        val next = UpcomingBirthdays.next(
            listOf(Person("A", 5, 1, null), Person("B", 13, 40, 2000)), today, 5
        )
        assertEquals(1, next.size)
        assertNull(next.single().age)
    }
}
