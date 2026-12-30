package coffee.wheres.app

import coffee.wheres.app.guide.Cafe
import coffee.wheres.app.guide.CafeDetail
import coffee.wheres.app.guide.CafeRoute
import coffee.wheres.app.guide.Distance
import coffee.wheres.app.guide.Envies
import coffee.wheres.app.guide.ExploreFilter
import coffee.wheres.app.guide.Grain
import coffee.wheres.app.guide.Heure
import coffee.wheres.app.guide.OpenStatus
import coffee.wheres.app.guide.Phone
import coffee.wheres.app.guide.Site
import coffee.wheres.app.guide.SiteLink
import java.time.Instant
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// Les mêmes exemples que l'app iOS (mobile/ios/tests/guide-test.swift) : les deux apps sont jugées sur les mêmes cas.
class GuideTest {
    private val week = """[{"weekday":0,"opens":"08:30","closes":"18:00"},{"weekday":1,"opens":"08:30","closes":"18:00"}]"""

    private fun cafe(slug: String = "a", name: String = "Café A (Centre)", tags: String = "[]", status: String = "published", hours: String = week, exceptions: String = "[]"): Cafe =
        Cafe.parse(JSONObject("""{"id":"$slug","status":"$status","slug":"$slug","name":"$name","address":"Rue Hors-Château 1","lat":50.64,"lon":5.57,"citySlug":"liege","countrySlug":"belgique","quartier":"Le Carré","tags":$tags,"hours":$hours,"exceptions":$exceptions,"champInconnu":1}"""))!!

    private fun at(iso: String) = Instant.parse(iso)
    private fun eq(why: String, s: OpenStatus, lead: String, rest: String?) { assertEquals(why, lead, s.lead); assertEquals(why, rest, s.rest) }

    // Lundi 21 décembre 2026, heure d'hiver : 09:00Z = 10 h à Bruxelles.
    private val c = cafe()
    private val monday = at("2026-12-21T09:00:00Z")

    @Test fun ouverture() {
        eq("ouvert", c.status(monday), "Ouvert", "jusqu’à 18\u202Fh")
        eq("bientôt fermé", c.status(at("2026-12-21T16:45:00Z")), "Ouvert", "Ferme dans 15 min")
        assertEquals(OpenStatus.State.SOON, c.status(at("2026-12-21T16:45:00Z")).state)
        eq("avant l'ouverture", c.status(at("2026-12-21T06:00:00Z")), "Fermé", "Rouvre à 8\u202Fh\u202F30")
        eq("le soir", c.status(at("2026-12-21T18:00:00Z")), "Fermé", "Rouvre demain à 8\u202Fh\u202F30")
        eq("mardi soir, fermé jusqu'à lundi", c.status(at("2026-12-22T18:00:00Z")), "Fermé", "Rouvre lundi")
        assertEquals(6 * 1440 + 510 - 19 * 60, c.status(at("2026-12-22T18:00:00Z")).next)
        // Heure d'été : 06:45Z = 8 h 45 à Bruxelles en juillet.
        eq("fuseau de Bruxelles en été", c.status(at("2026-07-06T06:45:00Z")), "Ouvert", "jusqu’à 18\u202Fh")
        eq("sans horaires", cafe(hours = "[]").status(monday), "Horaires à confirmer", null)
        assertEquals("Temporairement fermé", cafe(status = "temp_closed").status(Instant.now()).lead)
        assertTrue(c.status(monday).isOpen)
        assertFalse(c.status(at("2026-12-21T18:00:00Z")).isOpen)
    }

    @Test fun exceptions() {
        fun on(e: String, iso: String = "2026-12-21T09:00:00Z") = cafe(exceptions = "[$e]").status(at(iso))
        eq("fermeture exceptionnelle", on("""{"date":"2026-12-21","closed":true,"opens":null,"closes":null}"""), "Fermé", "Rouvre demain à 8\u202Fh\u202F30")
        eq("horaires particuliers passés", on("""{"date":"2026-12-21","closed":false,"opens":"10:00","closes":"12:00"}""", "2026-12-21T12:00:00Z"), "Fermé", "Rouvre demain à 8\u202Fh\u202F30")
        eq("férié non confirmé", on("""{"date":"2026-12-21","closed":true,"opens":null,"closes":null,"unconfirmed":true}"""), "Horaires à confirmer", null)
        eq("annonce sans heures", on("""{"date":"2026-12-21","closed":false,"opens":null,"closes":null}"""), "Horaires à confirmer", null)
        eq("veille d'un jour incertain : pas de reprise annoncée", on("""{"date":"2026-12-22","closed":true,"opens":null,"closes":null,"unconfirmed":true}""", "2026-12-21T18:00:00Z"), "Fermé", null)
    }

    /** Le téléphone reste à Bruxelles, le café non : lundi 21 décembre, 23:30Z, il est 18 h 30 à New York et déjà mardi 8 h 30 à Tokyo. */
    @Test fun fuseauDeLaVille() {
        val soir = at("2026-12-21T23:30:00Z")
        fun ville(tz: String, exceptions: String = "[]") = Cafe.parse(JSONObject("""{"id":"a","status":"published","slug":"a","name":"A","address":"R","lat":1.0,"lon":1.0,"citySlug":"v","countrySlug":"p","timezone":"$tz","hours":$week,"exceptions":$exceptions}"""))!!
        eq("New York, lundi soir", ville("America/New_York").status(soir), "Fermé", "Rouvre demain à 8\u202Fh\u202F30")
        eq("Tokyo, mardi matin", ville("Asia/Tokyo").status(soir), "Ouvert", "jusqu’à 18\u202Fh")
        val lundi = """[{"date":"2026-12-21","closed":true,"opens":null,"closes":null}]"""
        assertEquals("jour particulier encore à venir à New York", 1, ville("America/New_York", lundi).specialDays(soir).size)
        assertEquals("déjà passé à Tokyo", 0, ville("Asia/Tokyo", lundi).specialDays(soir).size)
        assertEquals("fuseau illisible : Bruxelles", c.zone, ville("Mars/Olympus").zone)
        val d = CafeDetail.parse("""{"timezone":"Asia/Tokyo","cafe":{"id":"a","slug":"a","name":"A","address":"R","lat":1,"lon":1,"citySlug":"v","countrySlug":"p","timezone":"Asia/Tokyo"}}""")!!
        assertEquals("fiche seule", "Asia/Tokyo", d.standalone!!.zone.id)
        assertEquals("liste d'avant le champ, complétée par la fiche", "Asia/Tokyo", c.merged(d).zone.id)
    }

    @Test fun apresMinuit() {
        val bar = cafe(hours = """[{"weekday":0,"opens":"18:00","closes":"02:00"}]""")
        eq("bar après minuit", bar.status(at("2026-12-22T00:10:00Z")), "Ouvert", "jusqu’à 2\u202Fh")
        eq("bar fermé", bar.status(at("2026-12-22T02:00:00Z")), "Fermé", "Rouvre lundi")
        assertEquals("jusqu’à minuit", cafe(hours = """[{"weekday":0,"opens":"18:00","closes":"00:00"}]""").status(at("2026-12-21T20:00:00Z")).rest)
    }

    @Test fun semaineEtJoursParticuliers() {
        assertEquals(7, c.week.size)
        assertEquals("8\u202Fh\u202F30–18\u202Fh", c.week[0].second)
        assertEquals("Fermé", c.week[6].second)
        assertTrue(cafe(hours = "[]").week.isEmpty())
        val noel = cafe(exceptions = """[{"date":"2026-12-20","closed":true,"opens":null,"closes":null},{"date":"2026-12-25","closed":true,"opens":null,"closes":null},{"date":"2026-12-26","closed":true,"opens":null,"closes":null},{"date":"2026-12-27","closed":true,"opens":null,"closes":null},{"date":"2026-12-31","closed":false,"opens":"08:00","closes":"14:00","note":"Réveillon"},{"date":"2027-01-01","closed":true,"opens":null,"closes":null,"unconfirmed":true}]""")
        val days = noel.specialDays(monday)
        assertEquals(listOf("du 25 au 27 décembre", "jeudi 31 décembre", "vendredi 1 janvier"), days.map { it.first })
        assertEquals(listOf("Fermé", "8\u202Fh–14\u202Fh · Réveillon", "Jour férié : horaires à confirmer"), days.map { it.second })
        assertEquals("27 décembre à 14\u202Fh\u202F05", Heure.stamp(at("2026-12-27T13:05:00Z")))
    }

    @Test fun filtres() {
        // Rien de coché garde tout ; envies cumulées ; recherche sans accents ; ouvert maintenant ; quartiers.
        val list = listOf(c, cafe("b", name = "Matcha Bar", tags = """["matcha","chiens"]""", hours = "[]"), cafe("c", name = "Torréfacteur Élan", tags = """["matcha"]"""))
        fun slugs(f: ExploreFilter) = f.apply(list, monday).map { it.slug }
        assertTrue(ExploreFilter().isEmpty)
        assertEquals(3, slugs(ExploreFilter()).size)
        assertEquals(listOf("b", "c"), slugs(ExploreFilter(tags = setOf("matcha"))))
        assertEquals(listOf("b"), slugs(ExploreFilter(tags = setOf("matcha", "chiens"))))
        assertEquals("horaires inconnus : jamais « ouvert »", listOf("c"), slugs(ExploreFilter(tags = setOf("matcha"), openNow = true)))
        assertEquals(listOf("c"), slugs(ExploreFilter(query = "torrefacteur ELAN")))
        assertEquals(listOf("b"), slugs(ExploreFilter(query = "chiens admis")))
        assertEquals(3, slugs(ExploreFilter(query = "hors chateau")).size)
        assertTrue(slugs(ExploreFilter(query = "cafe zinc")).isEmpty())
        assertEquals(listOf("matcha", "chiens"), Envies.available(list))
        assertEquals("Chiens admis", Envies.label("chiens"))
        assertNull("une envie inconnue n'est jamais affichée en identifiant brut", Envies.label("neuf"))
        assertEquals(listOf("matcha"), Envies.available(listOf(cafe("n", tags = """["neuf","matcha"]"""))))
        // Quartiers : du plus fourni au moins fourni, un seul à la fois, combinable avec les envies.
        val q = listOf(c.copy(quartier = "Centre"), cafe("b", tags = """["matcha"]""").copy(quartier = "Outremeuse"), cafe("z", tags = """["matcha"]""").copy(quartier = "Outremeuse"))
        assertEquals(listOf("Outremeuse", "Centre"), ExploreFilter.quartiers(q))
        assertEquals(listOf("Le Carré"), ExploreFilter.quartiers(list))
        assertEquals(listOf("b", "z"), ExploreFilter(quartier = "Outremeuse").apply(q, monday).map { it.slug })
        assertFalse(ExploreFilter(quartier = "Centre").isEmpty)
        assertTrue(ExploreFilter(tags = setOf("matcha"), quartier = "Centre").apply(q, monday).isEmpty())
        assertEquals("37 cafés à Liège", ExploreFilter.count(37, 37, "Liège", false))
        assertEquals("1 café à Liège", ExploreFilter.count(1, 1, null, false))
        assertEquals("1 café sur 37", ExploreFilter.count(1, 37, "Liège", true))
        assertEquals("7 cafés sur 37", ExploreFilter.count(7, 37, "Liège", true))
        assertEquals("Centre", c.branch)
        assertEquals("Café A", c.shortName)
        assertNull(cafe(name = "Sans antenne").branch)
    }

    @Test fun liens() {
        val yosh = "https://wheres.coffee/fr/belgique/liege/the-coffee-liege-yosh-club/"
        assertEquals(SiteLink.Fiche(CafeRoute("liege", "the-coffee-liege-yosh-club")), SiteLink.parse(yosh))
        assertEquals("le tampon reste au site", SiteLink.Web("$yosh?tampon=1"), SiteLink.parse("$yosh?tampon=1"))
        assertEquals(SiteLink.Explore(null), SiteLink.parse("https://wheres.coffee/fr/explore/"))
        assertEquals(SiteLink.Explore(ExploreFilter(query = "carré", tags = setOf("matcha"), openNow = true)), SiteLink.parse("https://wheres.coffee/fr/explore/?tag=matcha&tag=maintenant&q=carr%C3%A9"))
        for (web in listOf("https://wheres.coffee/fr/explore/?tag=ouvert", "https://wheres.coffee/fr/explore/?tag=matcha&tag=demain", "https://wheres.coffee/fr/explore/?tag=neuf", "https://wheres.coffee/fr/explore/?tri=likes", "https://wheres.coffee/fr/passport/", "https://wheres.coffee/en/explore/", "https://wheres.coffee/fr/belgique/liege/", "$yosh#horaires", "https://wheres.coffee/", "https://wheres.coffee/api/auth/magic-link/verify?token=x"))
            assertTrue(web, SiteLink.parse(web) is SiteLink.Web)
        // Frontière de confiance : tout ce qui n'est pas exactement le site est refusé.
        for (bad in listOf(
            "https://exemple.org/fr/explore/", "http://wheres.coffee/fr/explore/", "https://wheres.coffee.exemple.org/fr/explore/", "https://wheres.coffee@exemple.org/fr/explore/",
            "https://exemple.org@wheres.coffee/fr/explore/", "https://wheres.coffee:8443/fr/explore/", "https://wheres.coffee//exemple.org/fr/", "https://WHERES.COFFEE/fr/explore/",
            "javascript:alert(1)", "intent://wheres.coffee/fr/explore/#Intent;scheme=https;end", "file:///data/data/coffee.wheres.app/", "content://coffee.wheres.app/x", "", "pas une adresse", "https://wheres.coffee/fr/\\exemple.org/",
        )) assertEquals(bad, SiteLink.Outside, SiteLink.parse(bad))
        assertEquals(SiteLink.Outside, SiteLink.parse(null))
        assertTrue("segments hors forme : jamais une fiche", SiteLink.parse("https://wheres.coffee/fr/belgique/liege/..%2F..%2Fapi/") is SiteLink.Web)
        assertNull(CafeRoute.parse("liege/../x"))
        assertEquals(CafeRoute("liege", "kawa"), CafeRoute.parse("liege/kawa"))
    }

    @Test fun detail() {
        // La fixture du contrat, puis une réponse abîmée.
        val d = CafeDetail.parse(javaClass.getResource("/cafe-detail.json")!!.readText())!!
        assertEquals("Yosh Club", d.branch)
        assertEquals(2, d.photos.size)
        assertEquals("Matcha", d.tags?.first()?.label)
        assertNull(d.links?.facebook)
        assertEquals(listOf("2,80\u00A0€", "4,00\u00A0€", "4,50\u00A0€"), d.menu?.sections?.first()?.items?.map { it.price })
        assertNull(d.menu?.sections?.last()?.items?.last()?.price)
        assertEquals("https://wheres.coffee/brand/stickers/png/partenaires/sticker-yoshclub.png", d.stickerUrl)
        assertEquals(CafeRoute("liege", "the-coffee-liege-yosh-club"), d.standalone?.route)
        assertEquals("Quentin", d.standalone?.photo?.author)
        assertEquals("https://wheres.coffee/media/cafes/01MA9N5CG0D4TBRYV3KJF0Y3E6/5.w320.webp", Site.media(d.photos.first().thumb))
        assertNull("un média hors du site est ignoré", Site.media("https://exemple.org/x.png"))
        assertNull(Site.media("//exemple.org/x.png"))
        assertEquals("l'état du serveur, tel quel", OpenStatus(OpenStatus.State.OPEN, "Ouvert", "jusqu’à 18\u202Fh"), d.serverStatus)
        assertFalse(d.isStale(at("2026-12-28T09:01:59Z")))
        assertTrue("au-delà de deux minutes, la fiche relit", d.isStale(at("2026-12-28T09:02:01Z")))
        assertEquals(true, d.menu?.delivery)
        assertEquals("230 ml", d.menu?.sections?.first()?.items?.get(1)?.note)
        assertNull(d.menu?.sections?.first()?.items?.get(0)?.note)
        assertEquals("+32 4 223 02 32", Phone.label(d.links?.phone ?: ""))
        assertEquals("+32 470 12 34 56", Phone.label("+32470123456"))
        assertEquals("04 223 02 32", Phone.label("04 223 02 32"))
        val merged = c.merged(d)
        assertEquals(listOf("matcha latte", "cookies"), d.found)
        val dup = CafeDetail.parse("""{"cafe":{"id":"x","slug":"x","name":"X","tags":[{"tag":"matcha","label":"Matcha"},{"tag":"patisserie","label":"Pâtisserie"},{"tag":"neuf"}],"specialties":["matcha","patisserie","Iced latte","iced latte"]}}""")!!
        assertEquals("ni la casse ni les accents ne font un doublon", listOf("Iced latte"), dup.found)
        assertEquals(listOf("Matcha", "Pâtisserie"), dup.attributes)
        assertEquals("Définitivement fermé", cafe(status = "closed").status(monday).lead)
        assertEquals("Réveillon", merged.exceptions.first().note)
        assertEquals("9\u202Fh–18\u202Fh", merged.week[5].second)
        assertEquals(c.id, merged.id)

        val gone = CafeDetail.parse("""{"v":1,"cafe":{"id":"x","slug":"x","name":"X","status":"closed","open":{"state":"closed_for_good","lead":"Fermé définitivement","rest":null}}}""")!!
        assertNull(gone.standalone)
        assertEquals(OpenStatus.State.CLOSED_FOR_GOOD, gone.serverStatus.state)
        assertNull(gone.serverStatus.rest)
        assertTrue(gone.isStale(Instant.now()))

        val b = CafeDetail.parse("""{"cafe":{"id":"x","slug":"x","name":"X","lat":"nord","tags":"aucun","hours":null,"menu":{"sections":[{"items":[{"name":"Espresso","price":{"eur":2}}]}]},"open":7}}""")!!
        assertNull(b.lat); assertNull(b.tags); assertNull(b.open); assertNull(b.hours)
        assertEquals("Espresso", b.menu?.sections?.first()?.items?.first()?.name)
        assertEquals(OpenStatus.UNSURE, b.serverStatus)
        assertNull("sans identité : pas de fiche", CafeDetail.parse("""{"cafe":{"slug":"x"}}"""))
        assertNull("page HTML d'une panne : pas de détail", CafeDetail.parse("<!doctype html><title>503</title>"))
    }

    @Test fun liste() {
        assertEquals(emptyList<Cafe>(), Cafe.parseList("""{"v":1,"cafes":[]}"""))
        assertNull("page HTML d'une panne : pas de liste", Cafe.parseList("<!doctype html><title>503</title>"))
        assertNull(Cafe.parseList("""{"error":"x"}"""))
        // Une ligne abîmée ou un café fermé pour de bon ne retirent pas les autres.
        val ok = """{"id":"a","status":"published","slug":"a","name":"A","address":"Rue 1","lat":50.6,"lon":5.5,"citySlug":"liege","countrySlug":"belgique","hours":null,"tags":["matcha",7]}"""
        val list = Cafe.parseList("""{"v":1,"cafes":[$ok,{"id":"b"},7,${ok.replace("\"published\"", "\"closed\"")}]}""")
        assertNotNull(list)
        assertEquals(listOf("a"), list!!.map { it.slug })
        assertEquals(listOf("matcha"), list[0].tags)
        assertEquals("https://wheres.coffee/fr/belgique/liege/a/", list[0].url)
    }

    @Test fun grain() {
        // Le grain : seuils du site, mêmes cas que l'iPhone.
        val g = Grain()
        g.scrolled(60.0, 2000.0); assertFalse("toujours ouverte en haut de page", g.collapsed)
        g.scrolled(130.0, 2000.0); assertTrue("40 points de descente : repliée", g.collapsed)
        g.scrolled(300.0, 2000.0); g.scrolled(292.0, 2000.0); assertTrue("8 points de remontée : pas encore", g.collapsed)
        g.scrolled(286.0, 2000.0); assertFalse("12 points de remontée : rouverte", g.collapsed)
        g.scrolled(300.0, 2000.0); assertFalse(g.collapsed)
        g.scrolled(330.0, 2000.0); assertTrue("il faut redescendre franchement", g.collapsed)
        g.scrolled(2100.0, 2000.0); g.scrolled(2000.0, 2000.0); assertTrue("le rebond du bas ne rouvre pas", g.collapsed)
        g.scrolled(40.0, 2000.0); assertFalse(g.collapsed)
        g.scrolled(200.0, 2000.0, held = true); assertFalse("rien ne se replie pendant une saisie", g.collapsed)
        g.scrolled(400.0, 2000.0); assertTrue(g.collapsed)
        g.open(); assertFalse("grain touché, ou nouvel écran : rouverte", g.collapsed)
        g.scrolled(400.0, 2000.0); g.scrolled(430.0, 2300.0); assertFalse("on repart d'où l'écran se trouve", g.collapsed)
        g.scrolled(445.0, 2600.0); assertTrue(g.collapsed)
    }

    @Test fun formats() {
        assertEquals("120 m", Distance.label(118.0))
        assertEquals("10 m", Distance.label(2.0))
        assertEquals("1,2 km", Distance.label(1234.0))
        // Place Saint-Lambert → gare des Guillemins : environ 2 km.
        val m = Distance.meters(50.6451, 5.5734, 50.6243, 5.5666)
        assertTrue("$m", m > 2200 && m < 2500)
    }
}
