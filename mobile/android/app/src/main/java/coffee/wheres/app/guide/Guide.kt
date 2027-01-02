package coffee.wheres.app.guide

import java.net.URI
import java.net.URLDecoder
import java.text.Normalizer
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt
import org.json.JSONArray
import org.json.JSONObject

// Explorer et fiche natifs : décodage, état d'ouverture, filtres, liens, formats. Aucun import Android : tout se prouve en JVM
// (app/src/test/java/coffee/wheres/app/GuideTest.kt), sur les mêmes exemples que l'app iOS (mobile/ios/tests/guide-test.swift).
// Le métier reste au serveur : status() reprend statusAt (src/lib/open-status.ts) pour la liste seulement ; la fiche affiche `open`
// tel que le serveur le donne et le relit quand il vieillit (docs/api-mobile.md).

object Site {
    const val HOST = "wheres.coffee"
    const val BASE = "https://$HOST"

    /** Les médias du contrat sont des chemins relatifs au site ; toute autre forme est ignorée. */
    fun media(path: String?): String? = path?.takeIf { it.startsWith("/") && !it.startsWith("//") }?.let { BASE + it }
}

private val BRANCH_END = Regex("\\s*\\([^()]+\\)\\s*$")
private val BRANCH = Regex("\\(([^()]+)\\)\\s*$")
private val MARKS = Regex("\\p{Mn}+")

// Le fuseau d'un café sans `timezone` (liste gardée d'avant ce champ), et celui de la date de la liste gardée.
val ZONE: ZoneId = ZoneId.of("Europe/Brussels")

data class OpenStatus(val state: State, val lead: String, val rest: String? = null, /** Minutes avant la réouverture, quand elle est établie. */ val next: Int? = null) {
    enum class State(val key: String) { OPEN("open"), SOON("soon"), CLOSED("closed"), UNSURE("unsure"), TEMP_CLOSED("temp_closed"), CLOSED_FOR_GOOD("closed_for_good") }

    val isOpen get() = state == State.OPEN || state == State.SOON
    /** Fermé, pour le point de couleur : le texte dit toujours l'état. */
    val isShut get() = state == State.CLOSED || state == State.TEMP_CLOSED || state == State.CLOSED_FOR_GOOD
    val spoken get() = listOfNotNull(lead, rest).filter { it.isNotEmpty() }.joinToString(", ")

    companion object {
        val UNSURE = OpenStatus(State.UNSURE, "Horaires à confirmer")
        val TEMP_CLOSED = OpenStatus(State.TEMP_CLOSED, "Temporairement fermé")
        val CLOSED_FOR_GOOD = OpenStatus(State.CLOSED_FOR_GOOD, "Définitivement fermé")
    }
}

object Heure {
    val jours = listOf("lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche")
    private val mois = listOf("janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre")

    /** « 18 h », « 8 h 30 », « minuit » : jamais d'AM/PM. Espaces fines insécables, comme le site. */
    fun label(minutes: Int): String {
        val h = (minutes / 60) % 24
        val m = minutes % 60
        if (h == 0 && m == 0) return "minuit"
        return if (m == 0) "$h\u202Fh" else "$h\u202Fh\u202F" + m.toString().padStart(2, '0')
    }

    fun minutes(hhmm: String?): Int? {
        val p = hhmm?.split(":")?.mapNotNull { it.toIntOrNull() } ?: return null
        return if (p.size >= 2) p[0] * 60 + p[1] else null
    }

    fun date(key: String): LocalDate? = runCatching { LocalDate.parse(key) }.getOrNull()

    /** 0 = lundi. */
    fun weekday(date: LocalDate) = date.dayOfWeek.value - 1

    /** « 27 décembre » */
    fun dayMonth(date: LocalDate) = "${date.dayOfMonth} ${mois[date.monthValue - 1]}"

    /** « dimanche 27 décembre » */
    fun long(date: LocalDate) = "${jours[weekday(date)]} ${dayMonth(date)}"

    /** « 27 décembre à 14 h 05 », pour la date de la liste gardée. */
    fun stamp(at: Instant): String = at.atZone(ZONE).let { "${dayMonth(it.toLocalDate())} à ${label(it.hour * 60 + it.minute)}" }
}

data class Hours(val weekday: Int, val opens: String, val closes: String)

/** `unconfirmed` : férié sans annonce du café (appTimes, src/domain/cafes.ts). */
data class Special(val date: String, val closed: Boolean, val opens: String?, val closes: String?, val unconfirmed: Boolean = false, val note: String? = null)

data class Photo(val url: String?, val thumb: String?, val large: String?, val author: String?)

/** Ce que la pile de navigation retient d'une fiche : assez pour la retrouver après la mort du processus. */
data class CafeRoute(val city: String, val slug: String) {
    override fun toString() = "$city/$slug"

    companion object {
        private val SLUG = Regex("[a-z0-9-]{1,80}")
        fun of(city: String, slug: String) = if (SLUG.matches(city) && SLUG.matches(slug)) CafeRoute(city, slug) else null
        fun parse(s: String?): CafeRoute? = s?.split("/")?.takeIf { it.size == 2 }?.let { of(it[0], it[1]) }
    }
}

// org.json rend "null" pour un champ nul et convertit les types en silence : ces lectures strictes ignorent un champ mal formé.
internal fun JSONObject.str(key: String): String? = (opt(key) as? String)?.takeIf { it.isNotEmpty() }
internal fun JSONObject.num(key: String): Double? = (opt(key) as? Number)?.toDouble()
internal fun JSONObject.bool(key: String): Boolean? = opt(key) as? Boolean
internal fun JSONObject.obj(key: String): JSONObject? = opt(key) as? JSONObject
internal fun JSONObject.arr(key: String): JSONArray? = opt(key) as? JSONArray
internal fun <T : Any> JSONArray.objects(read: (JSONObject) -> T?): List<T> = (0 until length()).mapNotNull { (opt(it) as? JSONObject)?.let(read) }
internal fun JSONArray.strings(): List<String> = (0 until length()).mapNotNull { (opt(it) as? String)?.takeIf { s -> s.isNotEmpty() } }

internal fun readHours(a: JSONArray?): List<Hours> = a?.objects { o ->
    val day = o.num("weekday")?.toInt()
    val opens = o.str("opens")
    val closes = o.str("closes")
    if (day == null || opens == null || closes == null) null else Hours(day, opens, closes)
} ?: emptyList()

internal fun readSpecials(a: JSONArray?): List<Special> = a?.objects { o ->
    val date = o.str("date")
    val closed = o.bool("closed")
    if (date == null || closed == null) null else Special(date, closed, o.str("opens"), o.str("closes"), o.bool("unconfirmed") == true, o.str("note"))
} ?: emptyList()

internal fun readZone(o: JSONObject): ZoneId? = o.str("timezone")?.let { runCatching { ZoneId.of(it) }.getOrNull() }

internal fun readPhoto(o: JSONObject?): Photo? = o?.let { Photo(it.str("url"), it.str("thumb"), it.str("large"), it.str("author")) }

data class Cafe(
    val id: String, val status: String, val slug: String, val name: String, val address: String, val lat: Double, val lon: Double,
    val citySlug: String, val countrySlug: String, val hours: List<Hours> = emptyList(), val exceptions: List<Special> = emptyList(),
    val postalCode: String? = null, val cityName: String? = null, val quartier: String? = null, val tags: List<String> = emptyList(), val photo: Photo? = null,
    /** Fuseau de sa ville : ses horaires, « aujourd'hui » et « demain » s'y lisent, où que soit le téléphone. */ val zone: ZoneId = ZONE,
) {
    /** Sans l'antenne entre parenthèses, comme splitCafeName (src/lib/names.ts). */
    val shortName: String get() = name.replace(BRANCH_END, "")
    val branch: String? get() = BRANCH.find(name)?.groupValues?.get(1)?.trim()?.takeIf { it.isNotEmpty() }
    val route get() = CafeRoute(citySlug, slug)
    val url get() = "${Site.BASE}/fr/$countrySlug/$citySlug/$slug/"

    /** Créneaux du jour en minutes (au-delà de 1440 : après minuit). null : on ne sait pas (horaires absents, annonce sans heures, férié non confirmé). */
    fun slots(day: LocalDate): List<Pair<Int, Int>>? {
        val special = exceptions.filter { it.date == day.toString() }
        if (special.any { it.unconfirmed }) return null
        if (special.any { it.closed }) return emptyList()
        if (special.isEmpty() && hours.isEmpty()) return null
        val pairs = if (special.isEmpty()) hours.filter { it.weekday == Heure.weekday(day) }.map { it.opens to it.closes } else special.map { it.opens to it.closes }
        return pairs.map { (o, c) ->
            val a = Heure.minutes(o) ?: return null
            val b = Heure.minutes(c) ?: return null
            a to (if (b <= a) b + 1440 else b)
        }.sortedBy { it.first }
    }

    /** Même lecture que statusAt (src/lib/open-status.ts), à l'heure de sa ville. Jamais « fermé » quand on ne sait pas. */
    fun status(now: Instant): OpenStatus {
        if (status == "temp_closed") return OpenStatus.TEMP_CLOSED
        if (status == "closed") return OpenStatus.CLOSED_FOR_GOOD
        val z = now.atZone(zone)
        val min = z.hour * 60 + z.minute
        val day = z.toLocalDate()
        val today = slots(day)
        val eve = slots(day.minusDays(1))
        val near = eve.orEmpty().map { it.first - 1440 to it.second - 1440 } + today.orEmpty() + slots(day.plusDays(1)).orEmpty().map { it.first + 1440 to it.second + 1440 }
        near.firstOrNull { it.first <= min && min < it.second }?.let { current ->
            var end = current.second
            for ((a, b) in near) if (a <= end && b > end) end = b // deux créneaux qui se touchent
            return if (end - min <= 30) OpenStatus(OpenStatus.State.SOON, "Ouvert", "Ferme dans ${end - min} min")
            else OpenStatus(OpenStatus.State.OPEN, "Ouvert", "jusqu’à ${Heure.label(end)}")
        }
        if (today == null) return OpenStatus.UNSURE
        // Nuit d'un férié non confirmé : le créneau de la veille court peut-être encore.
        if (eve == null && hours.any { h ->
                val o = Heure.minutes(h.opens)
                val c = Heure.minutes(h.closes)
                h.weekday == Heure.weekday(day.minusDays(1)) && o != null && c != null && c <= o && min < c
            }) return OpenStatus.UNSURE
        today.firstOrNull { it.first > min }?.let {
            return OpenStatus(OpenStatus.State.CLOSED, "Fermé", "Rouvre à ${Heure.label(it.first)}", it.first - min)
        }
        for (n in 1..7) {
            val next = day.plusDays(n.toLong())
            val first = (slots(next) ?: break).firstOrNull() ?: continue // jour incertain : rien d'annoncé au-delà
            return OpenStatus(OpenStatus.State.CLOSED, "Fermé", if (n == 1) "Rouvre demain à ${Heure.label(first.first)}" else "Rouvre ${Heure.jours[Heure.weekday(next)]}", n * 1440 + first.first - min)
        }
        return OpenStatus(OpenStatus.State.CLOSED, "Fermé")
    }

    /** La semaine habituelle, lundi d'abord : « 8 h 30–18 h » (demi-cadratin sans espaces, comme src/lib/hours.ts), « Fermé ». Vide sans horaires. */
    val week: List<Pair<String, String>>
        get() = if (hours.isEmpty()) emptyList() else Heure.jours.mapIndexed { i, name ->
            val s = hours.filter { it.weekday == i }.sortedBy { it.opens }.mapNotNull { h ->
                val o = Heure.minutes(h.opens)
                val c = Heure.minutes(h.closes)
                if (o == null || c == null) null else "${Heure.label(o)}–${Heure.label(c)}"
            }
            name to (if (s.isEmpty()) "Fermé" else s.joinToString(", "))
        }

    /** Jours particuliers à venir : jours fermés qui se suivent réunis (« du 25 au 31 décembre »), comme groupClosed (src/lib/hours.ts). */
    fun specialDays(now: Instant): List<Pair<String, String>> {
        val today = now.atZone(zone).toLocalDate().toString()
        val out = mutableListOf<Triple<String, String, String>>() // premier jour, dernier jour, texte
        for (e in exceptions.filter { it.date >= today }.sortedBy { it.date }) {
            val o = Heure.minutes(e.opens)
            val c = Heure.minutes(e.closes)
            var text = when {
                e.unconfirmed -> "Jour férié : horaires à confirmer"
                e.closed -> "Fermé"
                o != null && c != null -> "${Heure.label(o)}–${Heure.label(c)}"
                else -> "Horaires à confirmer"
            }
            if (!e.note.isNullOrEmpty()) text += " · ${e.note}"
            val last = out.lastOrNull()
            if (last != null && last.third == text && e.closed && Heure.date(last.second)?.plusDays(1)?.toString() == e.date) out[out.lastIndex] = last.copy(second = e.date)
            else if (last == null || last.second != e.date || last.third != text) out.add(Triple(e.date, e.date, text))
        }
        return out.mapNotNull { (first, last, text) ->
            val a = Heure.date(first) ?: return@mapNotNull null
            val b = Heure.date(last) ?: return@mapNotNull null
            if (first == last) Heure.long(a) to text
            else "du ${if (first.take(7) == last.take(7)) a.dayOfMonth.toString() else Heure.dayMonth(a)} au ${Heure.dayMonth(b)}" to text
        }
    }

    /** La fiche avec les horaires du détail quand il est arrivé : mêmes règles, données plus fraîches. */
    fun merged(d: CafeDetail?): Cafe = if (d == null) this else copy(
        status = d.status ?: status, name = d.name, address = d.address ?: address, lat = d.lat ?: lat, lon = d.lon ?: lon,
        hours = d.hours ?: hours, exceptions = d.exceptions ?: exceptions, postalCode = d.postalCode ?: postalCode,
        cityName = d.cityName ?: cityName, quartier = d.quartier ?: quartier, tags = d.tags?.mapNotNull { it.tag } ?: tags, zone = d.zone ?: zone,
    )

    companion object {
        /** Une ligne de `/api/cafes.json`. null si l'identité ou le lieu manquent : la ligne est ignorée, pas la liste. */
        fun parse(o: JSONObject): Cafe? {
            return Cafe(
                id = o.str("id") ?: return null, status = o.str("status") ?: return null, slug = o.str("slug") ?: return null, name = o.str("name") ?: return null,
                address = o.str("address") ?: return null, lat = o.num("lat") ?: return null, lon = o.num("lon") ?: return null,
                citySlug = o.str("citySlug") ?: return null, countrySlug = o.str("countrySlug") ?: return null,
                hours = readHours(o.arr("hours")), exceptions = readSpecials(o.arr("exceptions")), postalCode = o.str("postalCode"), cityName = o.str("cityName"),
                quartier = o.str("quartier"), tags = o.arr("tags")?.strings() ?: emptyList(), photo = readPhoto(o.obj("photo")),
                zone = readZone(o) ?: ZONE,
            )
        }

        /** `{ "v": 1, "cafes": [...] }`. null : ce n'est pas notre JSON (page HTML d'une panne). Les cafés fermés pour de bon ne sont pas listés. */
        fun parseList(json: String): List<Cafe>? = runCatching { JSONObject(json).arr("cafes")?.objects(::parse)?.filter { it.status != "closed" } }.getOrNull()
    }
}

object Envies {
    /** Ordre et libellés de FILTER_TAGS et attrLabel (src/domain/cafes.ts, src/lib/explore-filters.ts). */
    val all = listOf(
        "specialty" to "Café de spécialité", "torrefaction" to "Torréfie sur place", "matcha" to "Matcha", "brunch" to "Brunch", "patisserie" to "Pâtisserie",
        "terrasse" to "Terrasse", "teletravail" to "Wi-Fi annoncé", "filtre" to "Café filtre", "chiens" to "Chiens admis",
    )
    /** null : une envie que cette version de l'app ne connaît pas. Elle ne s'affiche jamais en identifiant brut. */
    fun label(tag: String): String? = all.firstOrNull { it.first == tag }?.second

    /** Les envies que cette liste permet vraiment de filtrer, dans l'ordre du site. */
    fun available(cafes: List<Cafe>): List<String> {
        val present = cafes.flatMap { it.tags }.toSet()
        return all.map { it.first }.filter { it in present }
    }
}

data class ExploreFilter(val query: String = "", val tags: Set<String> = emptySet(), val openNow: Boolean = false, /** Un seul quartier à la fois, combinable avec les envies. */ val quartier: String? = null) {
    val isEmpty get() = query.isBlank() && tags.isEmpty() && !openNow && quartier == null

    /** Toutes les envies cochées à la fois ; la recherche lit le nom, l'adresse, le quartier et les envies. */
    fun apply(cafes: List<Cafe>, now: Instant): List<Cafe> {
        val words = fold(query).split(" ").filter { it.isNotEmpty() }
        return cafes.filter { cafe ->
            if (!cafe.tags.containsAll(tags)) return@filter false
            if (quartier != null && cafe.quartier != quartier) return@filter false
            if (openNow && !cafe.status(now).isOpen) return@filter false
            if (words.isEmpty()) return@filter true
            val hay = fold((listOf(cafe.name, cafe.address, cafe.quartier ?: "", cafe.postalCode ?: "") + cafe.tags.mapNotNull(Envies::label)).joinToString(" "))
            words.all { it in hay }
        }
    }

    companion object {
        /** Les quartiers de la liste, du plus fourni au moins fourni, puis par nom. */
        fun quartiers(cafes: List<Cafe>): List<String> =
            cafes.mapNotNull { it.quartier }.groupingBy { it }.eachCount().entries.sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenBy { it.key }).map { it.key }

        /** « 37 cafés à Liège », « 1 café à Liège », « 7 cafés sur 37 ». */
        fun count(shown: Int, total: Int, city: String?, filtered: Boolean): String = when {
            !filtered -> if (total == 1) "1 café à ${city ?: "Liège"}" else "$total cafés à ${city ?: "Liège"}"
            shown == 1 -> "1 café sur $total"
            else -> "$shown cafés sur $total"
        }

        /** Sans casse ni accents. */
        fun fold(s: String): String = Normalizer.normalize(s, Normalizer.Form.NFD).replace(MARKS, "").lowercase(Locale.FRENCH)
    }
}

/** Un lien reçu par l'app (App Link, raccourci, clic dans le site). Frontière de confiance : rien n'est cru avant d'être passé ici. */
sealed interface SiteLink {
    /** Explorer natif, avec les filtres du lien s'il en porte. */
    data class Explore(val filter: ExploreFilter?) : SiteLink
    /** Forme d'une fiche ; à confirmer contre la liste, d'autres pages du site ont cette forme. */
    data class Fiche(val route: CafeRoute) : SiteLink
    /** Une autre page du site, pour la webview. `url` est l'adresse vérifiée. */
    data class Web(val url: String) : SiteLink
    /** Pas une adresse du site : l'app n'en fait rien. */
    data object Outside : SiteLink

    companion object {
        private val SEGMENT = Regex("[a-z0-9-]{1,80}")

        fun parse(url: String?): SiteLink {
            if (url == null || url.length > 2048) return Outside
            val u = runCatching { URI(url) }.getOrNull() ?: return Outside
            // https, l'hôte exact, ni identifiants, ni port, ni chemin en « //hôte ».
            if (u.scheme != "https" || u.host != Site.HOST || u.rawUserInfo != null || u.port != -1) return Outside
            val path = u.rawPath.orEmpty()
            if (path.contains("//") || path.contains('\\')) return Outside
            val parts = path.split("/").filter { it.isNotEmpty() }
            if (u.rawFragment != null || parts.firstOrNull() != "fr" || !parts.all(SEGMENT::matches)) return Web(url)
            val items = u.rawQuery.orEmpty().split("&").filter { it.isNotEmpty() }.map {
                val kv = it.split("=", limit = 2)
                val value = runCatching { URLDecoder.decode(kv.getOrElse(1) { "" }, "UTF-8") }.getOrNull() ?: return Web(url)
                kv[0] to value
            }
            if (parts.size == 2 && parts[1] == "explore") {
                // Seuls `tag` et `q` ont un équivalent natif : un autre paramètre (tri, non visités) garde la page du site.
                if (!items.all { it.first == "tag" || it.first == "q" }) return Web(url)
                val tags = items.filter { it.first == "tag" }.map { it.second }.toSet()
                // « ouvert », « demain » et toute envie inconnue de l'app n'ont pas d'équivalent natif : la page du site les sert.
                if (!(tags - "maintenant").all { Envies.label(it) != null }) return Web(url)
                val filter = ExploreFilter(query = items.firstOrNull { it.first == "q" }?.second.orEmpty().take(80), tags = tags - "maintenant", openNow = "maintenant" in tags)
                return Explore(if (items.isEmpty()) null else filter)
            }
            if (parts.size == 4 && items.isEmpty()) return Fiche(CafeRoute(parts[2], parts[3]))
            return Web(url)
        }
    }
}

/** GET /api/cafes/{ville}/{café}.json. Tout est optionnel hors identité ; un champ mal formé est ignoré, pas la fiche. */
data class CafeDetail(
    val generatedAt: Instant?, val id: String, val slug: String, val name: String,
    val shortName: String?, val branch: String?, val address: String?, val postalCode: String?, val cityName: String?, val citySlug: String?, val countrySlug: String?,
    val quartier: String?, val status: String?, val description: String?, val priceNote: String?, val hoursVerifiedAt: String?, val url: String?,
    val lat: Double?, val lon: Double?, val tags: List<Tag>?, val specialties: List<String>, val photos: List<Photo>, val sticker: String?,
    val hours: List<Hours>?, val exceptions: List<Special>?, val open: OpenStatus?, val menu: Menu?, val links: Links?, val zone: ZoneId? = null,
) {
    data class Tag(val tag: String?, val label: String?)
    data class Links(val website: String?, val instagram: String?, val facebook: String?, val phone: String?)
    data class Menu(val priced: Boolean, /** Prix relevés sur une carte de livraison : à dire. */ val delivery: Boolean, val sections: List<Section>)
    data class Section(val name: String?, val detail: String?, val items: List<Item>)
    data class Item(val name: String?, /** « 230 ml » */ val note: String?, /** Déjà formaté : « 2,80 € ». */ val price: String?)

    /** L'état d'ouverture tel que le serveur le donne : lui connaît les jours fériés. Sans `open` lisible : « Horaires à confirmer ». */
    val serverStatus: OpenStatus get() = open ?: OpenStatus.UNSURE

    /** Plus de deux minutes : « Ferme dans 12 min » ne tient plus, la fiche relit. */
    fun isStale(now: Instant) = generatedAt?.let { Duration.between(it, now).seconds > 120 } ?: true

    /** Les attributs en pastilles : le libellé du serveur, à défaut le nôtre ; un identifiant inconnu n'est pas affiché. */
    val attributes: List<String> get() = tags.orEmpty().mapNotNull { it.label ?: it.tag?.let(Envies::label) }

    /** « On y trouve » : les spécialités, sans redire un attribut déjà en pastille (« matcha » sous « Matcha »), ni deux fois la même. */
    val found: List<String>
        get() {
            val seen = attributes.map { ExploreFilter.fold(it) }.toMutableSet()
            return specialties.filter { seen.add(ExploreFilter.fold(it)) }
        }

    /** Le dessin du café partenaire, un PNG relatif au site. */
    val stickerUrl get() = Site.media(sticker)

    /** Un café absent de la liste (fermé pour de bon, lien ancien) : la fiche tient avec le détail seul, s'il dit où il est. */
    val standalone: Cafe?
        get() {
            return Cafe(
                id = id, status = status ?: "published", slug = slug, name = name, address = address ?: return null, lat = lat ?: return null, lon = lon ?: return null,
                citySlug = citySlug ?: return null, countrySlug = countrySlug ?: return null, hours = hours ?: emptyList(), exceptions = exceptions ?: emptyList(),
                postalCode = postalCode, cityName = cityName, quartier = quartier, tags = tags?.mapNotNull { it.tag } ?: emptyList(), photo = photos.firstOrNull(), zone = zone ?: ZONE,
            )
        }

    companion object {
        /** null : pas notre JSON, ou pas d'identité. Tout statut autre que 200 est déjà écarté par l'appelant. */
        fun parse(json: String): CafeDetail? = runCatching {
            val root = JSONObject(json)
            val c = root.obj("cafe") ?: return null
            val open = c.obj("open")?.let { o ->
                val lead = o.str("lead") ?: return@let null
                OpenStatus(OpenStatus.State.entries.firstOrNull { it.key == o.str("state") } ?: OpenStatus.State.UNSURE, lead, o.str("rest"))
            }
            val menu = c.obj("menu")?.let { m ->
                Menu(m.bool("priced") == true, m.bool("delivery") == true, m.arr("sections")?.objects { s ->
                    Section(s.str("name"), s.str("detail"), s.arr("items")?.objects { i -> Item(i.str("name"), i.str("note"), i.num("price")?.let(Prix::label) ?: i.str("price")) } ?: emptyList())
                } ?: emptyList())
            }
            CafeDetail(
                generatedAt = root.str("generatedAt")?.let { runCatching { Instant.parse(it) }.getOrNull() },
                id = c.str("id") ?: return null, slug = c.str("slug") ?: return null, name = c.str("name") ?: return null,
                shortName = c.str("shortName"), branch = c.str("branch"), address = c.str("address"), postalCode = c.str("postalCode"), cityName = c.str("cityName"),
                citySlug = c.str("citySlug"), countrySlug = c.str("countrySlug"), quartier = c.str("quartier"), status = c.str("status"), description = c.str("description"),
                priceNote = c.str("priceNote"), hoursVerifiedAt = c.str("hoursVerifiedAt"), url = c.str("url"), lat = c.num("lat"), lon = c.num("lon"),
                tags = c.arr("tags")?.objects { Tag(it.str("tag"), it.str("label")) }, specialties = c.arr("specialties")?.strings() ?: emptyList(),
                photos = c.arr("photos")?.objects(::readPhoto) ?: emptyList(), sticker = c.obj("sticker")?.str("url"),
                hours = c.arr("hours")?.let(::readHours), exceptions = c.arr("exceptions")?.let(::readSpecials), open = open, menu = menu,
                links = c.obj("links")?.let { Links(it.str("website"), it.str("instagram"), it.str("facebook"), it.str("phone")) }, zone = readZone(c),
            )
        }.getOrNull()
    }
}

object Phone {
    /** « +3242230232 » devient « +32 4 223 02 32 » ; un mobile, « +32 470 12 34 56 ». Autre forme : telle quelle. */
    fun label(raw: String): String {
        val digits = raw.filter { it.isDigit() }
        if (!raw.startsWith("+32") || (digits.length != 10 && digits.length != 11)) return raw
        val rest = digits.drop(2)
        var i = 0
        return "+32 " + (if (rest.length == 9) listOf(3, 2, 2, 2) else listOf(1, 3, 2, 2)).joinToString(" ") { n -> rest.substring(i, i + n).also { i += n } }
    }
}

object Prix {
    /** « 3,50 € », avec une espace insécable. */
    fun label(euros: Double): String = String.format(Locale.ROOT, "%.2f", euros).replace('.', ',') + "\u00A0€"
}

object Distance {
    /** Hors des villes du guide, une distance ne dit rien. */
    const val REACH = 10_000.0

    fun meters(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
        val p1 = Math.toRadians(lat1)
        val p2 = Math.toRadians(lat2)
        val a = sin((p2 - p1) / 2).let { it * it } + cos(p1) * cos(p2) * sin(Math.toRadians(lon2 - lon1) / 2).let { it * it }
        return 2 * 6_371_000.0 * asin(sqrt(a))
    }

    /** « 120 m », « 1,2 km ». */
    fun label(meters: Double): String =
        if (meters < 995) "${max(10, (meters / 10).roundToInt() * 10)} m" else String.format(Locale.ROOT, "%.1f km", meters / 1000).replace('.', ',')
}

/**
 * Le grain : la barre basse se replie en grain quand on descend et se rouvre quand on remonte. Mêmes seuils que le site
 * (src/components/TabBar.astro) et que l'iPhone : toujours ouverte dans les 80 premiers points, repliée après 40 points de descente
 * franche, rouverte dès 12 points de remontée. Les mesures sont en dp.
 */
class Grain {
    var collapsed = false
        private set
    private var turn = 0.0
    private var last = 0.0
    private var started = false

    /** `offset` : défilement ; `end` : défilement maximal (le rebond ne compte pas). `held` : rien ne se replie pendant une saisie. */
    fun scrolled(offset: Double, end: Double, held: Boolean = false) {
        val y = offset.coerceIn(0.0, maxOf(0.0, end))
        if (!started) { started = true; turn = y; last = y } // première mesure d'un écran : on part d'où il est
        if ((y - last) * (last - turn) < 0) turn = last
        last = y
        if (y < 80 || y - turn < -12) collapsed = false else if (y - turn > 40 && !held) collapsed = true
    }

    /** Nouvel écran, ou grain touché : la barre est ouverte. */
    fun open() { started = false; collapsed = false }
}

/** Une liste de résultats ouverte depuis une fiche : une envie (« Matcha ») ou un quartier (« Le Carré »). Les filtres d'Explorer n'y sont pour rien. */
data class ListFilter(val tag: String? = null, val quartier: String? = null) {
    val title: String get() = quartier ?: tag?.let(Envies::label) ?: ""
    val filter: ExploreFilter get() = ExploreFilter(tags = setOfNotNull(tag), quartier = quartier)
}

/** Un écran de la pile native. La pile se dépile pas à pas : fiche, liste d'une envie, autre fiche, et retour dans l'ordre inverse. */
sealed interface Screen {
    data class Fiche(val route: CafeRoute) : Screen
    data class Liste(val list: ListFilter) : Screen

    val cafe: CafeRoute? get() = (this as? Fiche)?.route

    /** La forme gardée pour retrouver la pile après la mort du processus. */
    fun encode(): String = when (this) {
        is Fiche -> "c:$route"
        is Liste -> if (list.quartier != null) "q:${list.quartier}" else "t:${list.tag.orEmpty()}"
    }

    companion object {
        /** null : une forme que l'app ne connaît pas (ou plus) ; l'écran est écarté, pas la pile. */
        fun decode(s: String?): Screen? = when {
            s == null || s.length > 200 -> null
            s.startsWith("c:") -> CafeRoute.parse(s.substring(2))?.let(::Fiche)
            s.startsWith("q:") && s.length > 2 -> Liste(ListFilter(quartier = s.substring(2)))
            s.startsWith("t:") -> s.substring(2).takeIf { Envies.label(it) != null }?.let { Liste(ListFilter(tag = it)) }
            else -> null
        }
    }
}

/** Les vues de la fiche, comme le `Seg` du site : « Infos », « Les prix » si une carte est relevée, « Journal » pour un membre connecté. */
enum class FicheTab {
    INFOS, PRIX, JOURNAL;

    /** « Au menu » quand aucun prix n'est connu, comme le site. */
    fun label(priced: Boolean) = when (this) { INFOS -> "Infos"; JOURNAL -> "Journal"; PRIX -> if (priced) "Les prix" else "Au menu" }

    companion object {
        fun available(menu: CafeDetail.Menu?, signedIn: Boolean): List<FicheTab> =
            listOf(INFOS) + (if (menu?.sections?.any { it.items.isNotEmpty() } == true) listOf(PRIX) else emptyList()) + (if (signedIn) listOf(JOURNAL) else emptyList())
    }
}

/**
 * Ce que fait le tampon central de la barre : sur une fiche, le tampon de ce café (null sinon) ; ailleurs, ou si le café est fermé pour
 * de bon ou pas encore connu, le sélecteur général « Où es-tu ? ».
 */
/** La pile native, pas à pas. Jamais deux fois le même écran de suite : deux touchers rapides n'empilent pas deux fiches. */
object Pile {
    fun open(path: List<Screen>, route: CafeRoute): List<Screen> = push(path, Screen.Fiche(route))
    fun push(path: List<Screen>, screen: Screen): List<Screen> = if (path.lastOrNull() == screen) path else path + screen
    fun back(path: List<Screen>): List<Screen> = path.dropLast(1)
}

object StampTarget {
    fun resolve(top: Screen?, status: (CafeRoute) -> String?): CafeRoute? = top?.cafe?.takeIf { r -> status(r).let { it != null && it != "closed" } }
}

/** Comment une adresse arrive à la webview, et quand on la rejoue. Les adresses sont des chaînes déjà passées par SiteLink. */
object WebRetry {
    enum class Delivery { BRIDGE, LOAD }

    private fun uri(s: String?) = s?.let { runCatching { URI(it) }.getOrNull() }

    /**
     * Par le pont (appUrlOpen : le routeur du site change d'écran sans recharger, et Capacitor retient l'adresse tant que le site n'écoute
     * pas) ou par un chargement complet. Un lien du système passe par le pont tant que la webview est en premier chargement ou sur le site ;
     * si elle est ailleurs (page hors ligne), le pont ne livrerait rien maintenant : on charge. Une navigation de l'app ne passe par le pont
     * que si le site est chargé et au repos.
     */
    fun delivery(fromSystem: Boolean, current: String?, loading: Boolean, loadedOnce: Boolean, site: String): Delivery {
        val onSite = uri(current)?.host == site
        return if (fromSystem) (if (!loadedOnce || onSite) Delivery.BRIDGE else Delivery.LOAD) else if (onSite && !loading) Delivery.BRIDGE else Delivery.LOAD
    }

    /**
     * Rattrapage à 2,5 s : on ne recharge l'adresse que si la webview n'a pas bougé du tout depuis la demande et ne charge rien. Une adresse
     * qui redirige (connexion, lien magique à usage unique) a bougé : la rejouer présenterait son jeton deux fois. Jamais sous `/api/`, et
     * jamais pour un lien du système : le pont l'a reçu, rien ne prouve qu'il ne l'a pas livré (site lent).
     */
    fun shouldReload(target: String, before: String?, now: String?, loading: Boolean, fromSystem: Boolean): Boolean =
        !fromSystem && !loading && now == before && now != target && uri(target)?.path?.startsWith("/api/") != true

    /** La même adresse reçue deux fois dans la seconde (deux portes du système pour un même lien) : la seconde est ignorée. */
    fun isRepeat(last: Pair<String, Long>?, url: String, nowMs: Long): Boolean = last != null && last.first == url && nowMs - last.second in 0 until 1_000

    /** Connexion ouverte depuis une fiche (signet d'un invité) : ce que veut dire chaque adresse où passe la webview. */
    enum class SignIn { STAY, BACK_TO_FICHE, RELEASE }

    fun signIn(path: String, cafePath: String, isBack: Boolean): SignIn {
        val here = path.removeSuffix("/")
        return when {
            here == cafePath.removeSuffix("/") || isBack -> SignIn.BACK_TO_FICHE // connecté, le site revient au café ; ou retour à la page d'avant
            here == "/fr/connexion" || path.startsWith("/api/auth/") -> SignIn.STAY
            else -> SignIn.RELEASE // l'invité renonce et navigue dans le site : on ne le ramène pas d'un coup à la fiche
        }
    }
}

/**
 * Ce que le site dit d'un café pour la personne qui regarde : cœurs, le sien, et « À visiter » si elle est connectée.
 * Lu de GET /api/likes/?ids= et GET /api/favorites/?ids= ; ce qui manque reste null, rien n'est présumé.
 */
data class MemberState(val likes: Int? = null, val liked: Boolean? = null, /** null : la route n'a pas répondu. Faux : invité. */ val signedIn: Boolean? = null, val favorite: Boolean? = null) {
    enum class Tap { SIGN_IN, TOGGLE, READ }

    companion object {
        fun of(cafeId: String, likes: JSONObject?, favorites: JSONObject?): MemberState {
            val on = favorites?.bool("signedIn")
            return MemberState(
                likes = likes?.let { it.obj("counts")?.num(cafeId)?.toInt() ?: 0 },
                liked = likes?.let { l -> l.arr("liked")?.strings()?.contains(cafeId) ?: false },
                signedIn = on,
                favorite = if (on == true) favorites?.arr("favorites")?.strings()?.contains(cafeId) ?: false else null,
            )
        }

        /**
         * Toucher le cœur ou le signet. Les routes du site sont des bascules : sans connaître l'état, on retirerait ce qu'on voulait ajouter.
         * État inconnu : on le relit d'abord (READ), et s'il reste inconnu on ne fait rien et on le dit.
         */
        fun bookmarkTap(signedIn: Boolean?, favorite: Boolean?): Tap = if (signedIn == false) Tap.SIGN_IN else if (signedIn == true && favorite != null) Tap.TOGGLE else Tap.READ
        fun heartTap(liked: Boolean?): Tap = if (liked == null) Tap.READ else Tap.TOGGLE

        /**
         * L'état après une bascule envoyée. `status` null : la réponse est PERDUE (délai, webview partie) et le serveur a peut-être basculé ;
         * l'état redevient inconnu, ce qui oblige à relire avant le prochain toucher. Réponse 200 lisible : ce que le serveur confirme.
         * Toute autre réponse reçue (401, 404, 429) : rien n'a changé là-bas, l'ancienne valeur revient.
         */
        fun afterToggle(was: Boolean?, status: Int?, confirmed: Boolean?): Boolean? = when {
            status == null -> null
            status == 200 && confirmed != null -> confirmed
            else -> was
        }

        /**
         * Une lecture peut-elle écrire sa part ? Jamais pendant un envoi, ni si une bascule est partie depuis qu'elle a été lancée (`epoch`
         * a changé) : elle porterait un état d'avant. Sauf la lecture faite par la bascule elle-même, juste avant d'envoyer (`own`).
         */
        fun mayWrite(readEpoch: Int, epoch: Int, sending: Boolean, own: Boolean): Boolean = own || (!sending && readEpoch == epoch)
    }
}
