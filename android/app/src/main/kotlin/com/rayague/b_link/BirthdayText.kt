package com.rayague.b_link

import java.text.Normalizer
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

/** Ce qu'on a compris d'un texte : qui, et quand. Tout est facultatif. */
data class Found(
    val name: String? = null,
    val month: Int? = null,
    val day: Int? = null,
    val year: Int? = null,
    val phone: String? = null,
    val text: String = "",
) {
    val hasDate get() = month != null && day != null
}

/**
 * Repère un anniversaire dans un texte, en français et en anglais (sans
 * Android : testable). Tout se passe sur l'appareil.
 */
object BirthdayText {
    private const val WINDOW = 400
    private const val WORD = "(?:anniversaires?|annivs?|annifs?|birthdays?|bdays?|b-days?)"
    private val trigger = Regex("\\b$WORD\\b|\\bf\\w+ (?:mes|ses|les) \\d{1,3} ans\\b|\\bturn(?:s|ing)? \\d{1,3}\\b")

    /** Un autre genre d'anniversaire, ou de la publicité. */
    private val notABirth = Regex(
        "$WORD (?:de |d')?(?:notre |leur |du |de la |de l')?(?:mariage|rencontre|deces|mort|disparition|independance|entreprise|societe|marque|magasin|boutique|wedding)\\b"
    )
    private val advert = Regex("https?://|www\\.|\\bpromo|\\boffres?\\b|\\bcode\\b|\\bremise|\\bdiscount|\\bcoupon|\\bsoldes?\\b|\\d ?%")

    /** On me parle de mon propre anniversaire : rien à ajouter. */
    private val mine = Regex("\\b(?:ton|votre|your|ur|t')\\s?(?:\\w+ )?$WORD")

    private val firstPerson = Regex(
        "\\b(?:mon|my) (?:propre |own |\\d{1,3}(?:e|eme|th|st|nd|rd) )?$WORD|\\bf\\w+ mes \\d{1,3} ans\\b|\\bi(?:'m| am)? turn(?:ing)? \\d{1,3}\\b|\\bj'ai \\d{1,3} ans (?:aujourd'hui|demain)"
    )
    private val greeting = Regex("\\b(?:joyeux|bon|bel|tres bon|happy|hbd)\\s+$WORD\\b|\\bhbd\\b")

    private const val NAME = "([\\p{L}][\\p{L}'’-]*(?:\\s+\\p{Lu}[\\p{L}'’-]+){0,2})"

    // Mots qui ne sont jamais le prénom de quelqu'un.
    private val notNames = setOf(
        "ma", "mon", "mes", "ta", "ton", "tes", "sa", "son", "ses", "la", "le", "les", "l", "un", "une", "des", "du", "de", "d",
        "notre", "nos", "votre", "vos", "leur", "leurs", "ce", "cet", "cette", "ces", "quelqu'un", "qui", "quoi", "quand", "tout",
        "toi", "moi", "lui", "elle", "eux", "nous", "vous", "je", "tu", "il", "on", "et", "a", "au", "aux", "en", "demain", "hier",
        "aujourd'hui", "apres-demain", "ce soir", "samedi", "dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi",
        "encore", "mariage", "my", "your", "his", "her", "their", "our", "the", "to", "you", "u", "today", "tomorrow", "it", "its",
        "that", "this", "is", "was", "and", "for", "from", "dear", "cher", "chere", "boss", "all", "everyone", "tous", "toutes", "gros", "grosse",
        "champion", "bro", "frero", "ma belle", "happy", "joyeux", "bon", "mille", "plein", "que", "bonne", "bisous", "merci", "avec", "dans", "pour", "de la",
        "janvier", "fevrier", "mars", "avril", "mai", "juin", "juillet", "aout", "septembre", "octobre", "novembre", "decembre",
        "belated", "next", "last", "when", "what", "whose", "let", "here", "there", "fete", "surprise", "c'est", "monday", "tuesday", "wednesday",
        "thursday", "friday", "saturday", "sunday", "cadeau", "gateau", "gift", "cake", "party", "soiree"
    )

    private val months = listOf(
        "janvier|janv|january|jan", "fevrier|fevr|fev|february|feb", "mars|march|mar", "avril|avr|april|apr", "mai|may", "juin|june|jun",
        "juillet|juil|july|jul", "aout|august|aug", "septembre|sept|september|sep", "octobre|october|oct", "novembre|november|nov", "decembre|december|dec"
    )
    private val anyMonth = months.joinToString("|")
    private val weekdays = listOf("lundi|monday", "mardi|tuesday", "mercredi|wednesday", "jeudi|thursday", "vendredi|friday", "samedi|saturday", "dimanche|sunday")

    private val dayMonth = Regex("\\b(\\d{1,2}|premier)\\s?(?:er|st|nd|rd|th)?\\s+(?:of\\s+)?($anyMonth)\\b\\.?(?:,?\\s+(\\d{4}))?")
    private val monthDay = Regex("\\b($anyMonth)\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b(?!:)(?:,?\\s+(\\d{4}))?")
    private val iso = Regex("\\b(\\d{4})-(\\d{2})-(\\d{2})\\b")
    private val numeric = Regex("(?<![\\d/.-])(\\d{1,2})([/.-])(\\d{1,2})(?:\\2(\\d{4}|\\d{2}))?(?![\\d/]|\\.\\d)")
    private val theDay = Regex("\\b(?:le|the|on the)\\s+(\\d{1,2})(?:er|st|nd|rd|th)?\\b(?!\\s*(?:h\\b|heures?|:|ans|%|/|\\d))")
    private val inDays = Regex("\\b(?:dans|in)\\s+(\\d{1,2}|une?|deux|trois|two|three|a)\\s+(jours?|days?|semaines?|weeks?)\\b")
    private val age = Regex("\\b(?:mes|ses|tes|les|j'ai|turn(?:s|ing)?|a)\\s+(\\d{1,3})(?:\\s+ans)?\\b|\\b(\\d{1,3})(?:st|nd|rd|th|e|eme)\\s+$WORD")

    /** Minuscules sans accents, lettre à lettre : les positions restent les mêmes. */
    internal fun fold(s: String): String = buildString(s.length) {
        for (c in s) {
            val base = when (c) {
                '’', '‘', '`' -> '\''
                '\u00a0', '\u202f' -> ' '
                else -> Normalizer.normalize(c.toString(), Normalizer.Form.NFD)[0].lowercaseChar()
            }
            append(base)
        }
    }

    /** Autour du mot « anniversaire » : inutile d'analyser un roman. */
    private fun around(text: String): String {
        if (text.length <= WINDOW) return text
        val at = trigger.find(fold(text.take(20_000)))?.range?.first ?: 0
        val from = (at - WINDOW / 2).coerceAtLeast(0)
        return text.substring(from, (from + WINDOW).coerceAtMost(text.length))
    }

    fun mentions(text: String): Boolean {
        val t = fold(text)
        return trigger.containsMatchIn(t) && !notABirth.containsMatchIn(t) && !advert.containsMatchIn(t)
    }

    /**
     * Un message reçu. [sender] : son auteur. null s'il n'y a personne à
     * proposer (publicité, ou vœux qui me sont adressés).
     */
    fun inMessage(message: String, sender: String?, today: LocalDate): Found? {
        val text = around(message)
        if (!mentions(text)) return null
        val t = fold(text)
        val named = nameIn(text, t)
        val self = firstPerson.containsMatchIn(t)
        if (named == null && !self && (mine.containsMatchIn(t) || greeting.containsMatchIn(t))) return null
        val phone = sender?.takeIf { !self || named == null }?.let(::phoneOf)
        val who = named ?: sender?.takeIf { self && phone == null }?.trim()
        val date = dateIn(t, today, present = named != null || self)
        return Found(who, date?.monthValue, date?.dayOfMonth, date?.let { yearIn(t, it, today) }, if (self) phone else null, text.trim())
    }

    /** Un texte choisi par la personne (sélection, partage) : on prend ce qu'on peut. */
    fun inSelection(selection: String, today: LocalDate): Found {
        val text = around(selection)
        val t = fold(text)
        val about = trigger.containsMatchIn(t)
        // Sans parler d'anniversaire, « demain » ne veut rien dire ici.
        val date = if (about) dateIn(t, today, present = nameIn(text, t) != null) else writtenDate(t, today)
        // « Léa Dossou », « Léa 12 mars » : ce qui reste une fois la date retirée.
        val rest = listOf(dayMonth, monthDay, iso, numeric).fold(text) { s, r ->
            r.find(fold(s))?.let { s.removeRange(it.range) } ?: s
        }.trim(' ', ',', ':', '-', '.', '\n', '(', ')')
        val bare = rest.takeIf {
            !trigger.containsMatchIn(t) && it.length in 2..40 && it.split(Regex("\\s+")).size <= 4 &&
                Regex("^\\p{Lu}[\\p{L}'’. -]*$").matches(it) && fold(it) !in notNames
        }
        return Found(nameIn(text, t) ?: bare, date?.monthValue, date?.dayOfMonth, date?.let { yearIn(t, it, today) }, null, text.trim())
    }

    private fun phoneOf(s: String): String? =
        s.trim().takeIf { Regex("^\\+?[\\d\\s().-]{7,20}$").matches(it) }

    // ---------- Qui ----------
    private fun nameIn(text: String, t: String): String? {
        val patterns = listOf(
            // anniversaire de Léa, birthday of Paul
            Regex("\\b$WORD\\s+(?:de |d'|a |of |chez )\\s*(?=(.*))"),
            // Joyeux anniversaire (à toi) Léa
            Regex("(?:joyeux|bon|bel|happy)\\s+$WORD\\s*,?\\s*(?:a toi |to you |mon cher |ma chere |cher |chere |dear )?(?=(.*))"),
            // les 30 ans de Léa
            Regex("\\bles \\d{1,3} ans (?:de |d')(?=(.*))"),
        )
        for (p in patterns) {
            for (m in p.findAll(t)) {
                val start = m.range.last + 1
                if (start > text.length) continue
                // « joyeux anniversaire à tous » : le « à » du premier motif.
                clean(Regex("^$NAME").find(text.substring(start.coerceAtMost(text.length)))?.value, greeted = p != patterns[0])?.let { return it }
            }
        }
        // Léa's birthday, Léa's 30th birthday
        Regex("(?<![\\p{L}'’])([\\p{L}-]+(?:\\s[\\p{Lu}][\\p{L}-]+)?)['’]s\\s+(?:\\d{1,3}(?:st|nd|rd|th)\\s+)?(?i:birthday|bday|b-day)").find(text)
            ?.let { clean(it.groupValues[1], greeted = false) }?.let { return it }
        // Léa fête son anniversaire, Léa turns 30
        Regex("(\\p{Lu}[\\p{L}'’-]+(?:\\s\\p{Lu}[\\p{L}-]+)?)\\s+(?:va |vient de )?(?:f[êe]te\\w*|a|aura|turns|is turning|celebrates)\\s+(?:son\\s+anniv\\w*|ses \\d{1,3} ans|\\d{1,3}\\b|(?:his|her|their)\\s+b)").find(text)
            ?.let { clean(it.groupValues[1], greeted = false) }?.let { return it }
        return null
    }

    /** [greeted] : après « joyeux anniversaire », un mot sans majuscule n'est pas un prénom. */
    private fun clean(raw: String?, greeted: Boolean): String? {
        var words = raw?.trim()?.split(Regex("\\s+")) ?: return null
        val first = fold(words.first())
        if (first in notNames || first.length < 2 || trigger.matches(first)) return null
        if (greeted && !words.first()[0].isUpperCase()) return null
        words = words.takeWhile { fold(it) !in notNames && !anyMonth.split('|').contains(fold(it)) }
        if (words.size > 1 && !words[1][0].isUpperCase()) words = words.take(1)
        return words.joinToString(" ") { it.replaceFirstChar(Char::uppercaseChar) }.takeIf { it.length in 2..40 }
    }

    // ---------- Quand ----------
    /** Une date écrite en toutes lettres ou en chiffres. */
    private fun writtenDate(t: String, today: LocalDate): LocalDate? {
        iso.find(t)?.let { m -> of(m.groupValues[1].toInt(), m.groupValues[2].toInt(), m.groupValues[3].toInt())?.let { return it } }
        dayMonth.find(t)?.let { m ->
            val d = m.groupValues[1].let { if (it == "premier") 1 else it.toInt() }
            of(yearOr(m.groupValues[3], today), month(m.groupValues[2]), d)?.let { return it }
        }
        monthDay.find(t)?.let { m -> of(yearOr(m.groupValues[3], today), month(m.groupValues[1]), m.groupValues[2].toInt())?.let { return it } }
        numeric.findAll(t).forEach { m ->
            val a = m.groupValues[1].toInt(); val b = m.groupValues[3].toInt()
            val y = m.groupValues[4].let { y -> if (y.length == 2) (if (y.toInt() + 2000 > today.year) "19$y" else "20$y") else y }
            // Jour d'abord ; l'ordre américain seulement s'il est le seul possible.
            (of(yearOr(y, today), b, a) ?: of(yearOr(y, today), a, b))?.let { return it }
        }
        return null
    }

    private fun dateIn(t: String, today: LocalDate, present: Boolean): LocalDate? {
        writtenDate(t, today)?.let { return it }
        if (Regex("\\b(?:apres-demain|apres demain|day after tomorrow)\\b").containsMatchIn(t)) return today.plusDays(2)
        if (Regex("\\b(?:demain|tomorrow|tmrw)\\b").containsMatchIn(t)) return today.plusDays(1)
        if (Regex("\\b(?:avant-hier)\\b").containsMatchIn(t)) return today.minusDays(2)
        if (Regex("\\b(?:hier|yesterday)\\b").containsMatchIn(t)) return today.minusDays(1)
        if (Regex("\\b(?:aujourd'hui|auj|ce soir|ce matin|today|tonight)\\b").containsMatchIn(t)) return today
        inDays.find(t)?.let { m ->
            val n = when (val v = m.groupValues[1]) { "un", "une", "a" -> 1; "deux", "two" -> 2; "trois", "three" -> 3; else -> v.toInt() }
            return today.plusDays(if (m.groupValues[2].startsWith("s") || m.groupValues[2].startsWith("w")) n * 7L else n.toLong())
        }
        weekdays.forEachIndexed { i, names ->
            val m = Regex("\\b(?:$names)\\b(\\s+(?:dernier|passe))?").find(t) ?: return@forEachIndexed
            val day = DayOfWeek.of(i + 1)
            val past = m.groupValues[1].isNotEmpty() || Regex("\\blast (?:$names)").containsMatchIn(t)
            return today.with(if (past) TemporalAdjusters.previous(day) else TemporalAdjusters.nextOrSame(day))
        }
        theDay.find(t)?.let { m ->
            val d = m.groupValues[1].toInt()
            if (d in 1..31) for (k in 0..2L) {
                val month = today.plusMonths(k)
                if (d <= month.lengthOfMonth()) month.withDayOfMonth(d).let { if (!it.isBefore(today)) return it }
            }
        }
        // « C'est mon anniversaire ! », « Joyeux anniversaire Léa » : aujourd'hui.
        val now = Regex("\\b(?:c'est|c|it's|its|it is|cest)\\s+(?:l'|mon|my|the\\s|\\p{L}+'s)\\s?(?:\\w+ )?$WORD").containsMatchIn(t) || greeting.containsMatchIn(t)
        val vague = Regex("\\b(?:bientot|soon|quand|when|mois|month|semaine|week)\\b").containsMatchIn(t)
        return if (present && now && !vague) today else null
    }

    /** Année de naissance : écrite en entier, ou déduite de l'âge fêté. */
    private fun yearIn(t: String, date: LocalDate, today: LocalDate): Int? {
        if (date.year < today.year - 1) return date.year.takeIf { "$it" in t || "%02d".format(it % 100) in t && date.year != 2000 }
        val m = age.find(t) ?: return null
        val years = (m.groupValues[1].ifEmpty { m.groupValues[2] }).toInt()
        // L'année où l'on fête cet âge : celle de l'anniversaire dont on parle.
        val fete = if (date.isBefore(today.minusDays(60))) date.year + 1 else date.year
        return if (years in 1..110) fete - years else null
    }

    private fun yearOr(y: String, today: LocalDate): Int = y.toIntOrNull()?.takeIf { it in 1900..today.year } ?: today.year

    private fun month(s: String): Int = months.indexOfFirst { s in it.split('|') } + 1

    private fun of(y: Int, m: Int, d: Int): LocalDate? =
        // Un 29 février donné sans année doit rester un 29 février.
        runCatching { LocalDate.of(y, m, d) }.getOrNull() ?: if (m == 2 && d == 29) LocalDate.of(2000, 2, 29) else null
}

/** Fiche de contact partagée (WhatsApp, carnet) : nom, téléphone, anniversaire. */
object VCard {
    fun read(raw: String, today: LocalDate): Found? {
        val lines = raw.replace(Regex("\\r?\\n[ \\t]"), "").split(Regex("\\r?\\n"))
        fun value(key: String) = lines.firstOrNull { it.substringBefore(':').substringBefore(';').substringAfterLast('.').equals(key, true) }
            ?.let { line ->
                val v = line.substringAfter(':', "")
                if (line.substringBefore(':').contains("QUOTED-PRINTABLE", true)) quoted(v) else v
            }?.replace("\\,", ",")?.trim()?.ifEmpty { null }
        val name = value("FN") ?: value("N")?.split(';')?.take(2)?.reversed()?.joinToString(" ")?.trim()?.ifEmpty { null }
        if (name == null && value("TEL") == null) return null
        // 1998-03-12, 19980312, --0312, --03-12
        val b = value("BDAY")?.let { Regex("^(\\d{4}|--)-?(\\d{2})-?(\\d{2})").find(it) }
        val month = b?.groupValues?.get(2)?.toInt(); val day = b?.groupValues?.get(3)?.toInt()
        val ok = month != null && day != null && month in 1..12 && day in 1..31
        val year = b?.groupValues?.get(1)?.toIntOrNull()?.takeIf { it in 1900..today.year }
        return Found(name, month.takeIf { ok }, day.takeIf { ok }, year.takeIf { ok }, value("TEL"))
    }

    private fun quoted(s: String): String {
        val out = java.io.ByteArrayOutputStream(); var i = 0
        while (i < s.length) {
            val hex = if (s[i] == '=' && i + 2 < s.length) s.substring(i + 1, i + 3).toIntOrNull(16) else null
            if (hex != null) { out.write(hex); i += 3 } else { out.write(s[i].toString().toByteArray()); i++ }
        }
        return out.toString("UTF-8")
    }
}
