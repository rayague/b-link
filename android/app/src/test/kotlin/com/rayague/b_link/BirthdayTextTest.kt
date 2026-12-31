package com.rayague.b_link

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class BirthdayTextTest {
    // Un mercredi.
    private val today = LocalDate.of(2026, 12, 30)

    /** « nom jour/mois/année », « ? » pour ce qui n'est pas dit, « - » si rien n'est proposé. */
    private fun msg(text: String, from: String = "Awa") = show(BirthdayText.inMessage(text, from, today))
    private fun sel(text: String) = show(BirthdayText.inSelection(text, today))
    private fun show(f: Found?) = f?.let { "${it.name ?: "?"} ${if (it.hasDate) "${it.day}/${it.month}" else "?"}${it.year?.let { y -> "/$y" } ?: ""}" } ?: "-"

    private fun check(vararg cases: Pair<String, String>) =
        assertEquals(cases.joinToString("\n") { "${it.first} => ${it.second}" }, cases.joinToString("\n") { "${it.first} => ${msg(it.first)}" })

    @Test
    fun `someone talks about their own birthday`() = check(
        "C'est mon anniversaire aujourd'hui !" to "Awa 30/12",
        "c'est mon anniv 🎂" to "Awa 30/12",
        "Mon anniversaire c'est le 12 mars" to "Awa 12/3",
        "mon anniv c samedi, tu viens ?" to "Awa 2/1",
        "Je fête mes 30 ans samedi" to "Awa 2/1/1997",
        "Tu as oublié mon anniversaire..." to "Awa ?",
        "Mon anniversaire est dans 3 jours" to "Awa 2/1",
        "mon anniversaire c'est le 5" to "Awa 5/1",
        "Mon anniversaire : 12/03/1998" to "Awa 12/3/1998",
        "Je suis né le 1er mai 1990, c'est mon anniversaire bientôt" to "Awa 1/5/1990",
        "My birthday is on March 12th" to "Awa 12/3",
        "It's my birthday tomorrow!!" to "Awa 31/12",
        "my bday is 25 dec" to "Awa 25/12",
        "I'm turning 40 on friday" to "Awa 1/1/1987",
        "Mon anniversaire est le 29 février" to "Awa 29/2",
    )

    @Test
    fun `someone talks about another person`() = check(
        "Demain c'est l'anniversaire de Léa" to "Léa 31/12",
        "N'oublie pas l'anniversaire de Tonton Paul dimanche" to "Tonton Paul 3/1",
        "anniv de lea demain" to "Lea 31/12",
        "L'anniversaire d'Émilie est le 14 juillet" to "Émilie 14/7",
        "On fête les 30 ans de Kofi vendredi" to "Kofi 1/1/1997",
        "Léa fête son anniversaire samedi" to "Léa 2/1",
        "Joyeux anniversaire Marie-Claire ! 🎉" to "Marie-Claire 30/12",
        "Happy birthday Paul!" to "Paul 30/12",
        "It's Sarah's birthday on June 3" to "Sarah 3/6",
        "Sarah's 30th birthday is today" to "Sarah 30/12/1996",
        "Hier c'était l'anniversaire de Jean" to "Jean 29/12",
        "C'est quand l'anniversaire de Fatou ?" to "Fatou ?",
        "Samedi c'est l'anniversaire de ma sœur" to "? 2/1",
    )

    @Test
    fun `nothing to add`() = check(
        "Joyeux anniversaire !! 🎂" to "-",
        "Joyeux anniversaire mon frère, plein de bonheur" to "-",
        "Joyeux anniversaire à toi" to "-",
        "happy birthday to you" to "-",
        "C'est quand ton anniversaire ?" to "-",
        "Merci pour ton anniversaire, c'était top" to "-",
        "Pour votre anniversaire, -20% avec le code FETE" to "-",
        "Offre anniversaire : https://boutique.example" to "-",
        "C'est notre anniversaire de mariage demain" to "-",
        "On se voit à 18h ?" to "-",
        "" to "-",
    )

    @Test
    fun `an unknown number keeps the phone, not a fake name`() {
        val f = BirthdayText.inMessage("c'est mon anniversaire demain", "+229 01 97 00 00 00", today)!!
        assertNull(f.name); assertEquals("+229 01 97 00 00 00", f.phone); assertEquals(31, f.day)
    }

    @Test
    fun `selected or shared text`() {
        assertEquals("Léa Dossou 12/3", sel("Léa Dossou 12 mars"))
        assertEquals("Léa ?", sel("Léa"))
        assertEquals("? 12/3/1998", sel("12/03/1998"))
        assertEquals("? 12/3/1998", sel("1998-03-12"))
        assertEquals("? 25/12", sel("12/25"))
        assertEquals("Paul 4/6", sel("anniversaire de Paul le 4 juin"))
        assertEquals("? ?", sel("on se retrouve à la gare à 18h30 demain ou pas"))
    }

    @Test
    fun `ordinary sentences are never proposed`() {
        for (s in listOf("Demain réunion à 9h", "J'ai 30 ans d'expérience", "le 12 on part", "La fête était top"))
            assertNull(s, BirthdayText.inMessage(s, "Awa", today))
    }

    @Test
    fun `contact cards`() {
        val card = "BEGIN:VCARD\r\nVERSION:3.0\r\nN:Dossou;Léa;;;\r\nFN:Léa Dossou\r\nitem1.TEL;waid=229:+229 97 00 00 00\r\nBDAY:1998-03-12\r\nEND:VCARD"
        assertEquals(Found("Léa Dossou", 3, 12, 1998, "+229 97 00 00 00"), VCard.read(card, today))
        assertEquals(Found("Zoé", 2, 29, null, null), VCard.read("BEGIN:VCARD\nFN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:Zo=C3=A9\nBDAY:--0229\nEND:VCARD", today))
        assertNull(VCard.read("bonjour", today))
    }

    @Test
    fun `hostile text stays harmless`() {
        val junk = listOf("anniversaire ".repeat(3000), "anniversaire de " + "A".repeat(20000), "joyeux anniversaire de de de d' " + "é".repeat(5000), "31/31/9999 anniversaire de X 99/99")
        for (s in junk) { val t = System.nanoTime(); BirthdayText.inMessage(s, "Awa", today); BirthdayText.inSelection(s, today); assert(System.nanoTime() - t < 1_500_000_000) }
    }
}
