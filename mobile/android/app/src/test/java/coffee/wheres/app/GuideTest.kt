package coffee.wheres.app

import coffee.wheres.app.guide.Cafe
import coffee.wheres.app.guide.CafeDetail
import coffee.wheres.app.guide.CafeRoute
import coffee.wheres.app.guide.Distance
import coffee.wheres.app.guide.Envies
import coffee.wheres.app.guide.ExploreFilter
import coffee.wheres.app.guide.FicheTab
import coffee.wheres.app.guide.ListFilter
import coffee.wheres.app.guide.MemberState
import coffee.wheres.app.guide.Screen
import coffee.wheres.app.guide.StampTarget
import coffee.wheres.app.guide.WebRetry
import coffee.wheres.app.guide.Grain
import coffee.wheres.app.guide.Heure
import coffee.wheres.app.guide.OpenStatus
import coffee.wheres.app.guide.Phone
import coffee.wheres.app.guide.Pile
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

    @Test fun vuesEtPile() {
        // Vues de la fiche : selon le menu et la connexion.
        fun menu(json: String) = CafeDetail.parse("""{"cafe":{"id":"x","slug":"x","name":"X","menu":$json}}""")!!.menu
        val carte = menu("""{"priced":true,"sections":[{"name":"Cafés","items":[{"name":"Espresso","price":2.8}]}]}""")
        assertEquals("un seul onglet : pas de sélecteur", listOf(FicheTab.INFOS), FicheTab.available(null, false))
        assertEquals(listOf(FicheTab.INFOS, FicheTab.PRIX), FicheTab.available(carte, false))
        assertEquals(listOf(FicheTab.INFOS, FicheTab.PRIX, FicheTab.JOURNAL), FicheTab.available(carte, true))
        assertEquals(listOf(FicheTab.INFOS, FicheTab.JOURNAL), FicheTab.available(null, true))
        assertEquals("une carte sans article n'est pas une carte", listOf(FicheTab.INFOS), FicheTab.available(menu("""{"priced":true,"sections":[{"name":"Vide","items":[]}]}"""), false))
        assertEquals("Les prix", FicheTab.PRIX.label(true)); assertEquals("Au menu", FicheTab.PRIX.label(false)); assertEquals("Journal", FicheTab.JOURNAL.label(true)); assertEquals("Infos", FicheTab.INFOS.label(false))

        // Tampon central : le café de la fiche à l'écran, sinon le sélecteur général (null).
        val here = CafeRoute("liege", "a")
        val states = mapOf("a" to "published", "ferme" to "closed", "pause" to "temp_closed")
        val known = { r: CafeRoute -> states[r.slug] }
        assertNull("Explorer : « Où es-tu ? »", StampTarget.resolve(null, known))
        assertEquals("fiche : ce café, sans le redemander", here, StampTarget.resolve(Screen.Fiche(here), known))
        assertNull("fermé pour de bon : pas de tampon", StampTarget.resolve(Screen.Fiche(CafeRoute("liege", "ferme")), known))
        assertEquals(CafeRoute("liege", "pause"), StampTarget.resolve(Screen.Fiche(CafeRoute("liege", "pause")), known))
        assertNull("café pas encore connu : rien de présumé", StampTarget.resolve(Screen.Fiche(CafeRoute("liege", "inconnu")), known))
        assertNull(StampTarget.resolve(Screen.Liste(ListFilter(tag = "matcha")), known))

        // Attribut ou quartier → liste filtrée → autre fiche → retour pas à pas ; les filtres d'Explorer ne bougent pas.
        val q = listOf(c.copy(quartier = "Centre"), cafe("b", tags = """["matcha"]""").copy(quartier = "Outremeuse"), cafe("z", tags = """["matcha"]""").copy(quartier = "Outremeuse"))
        val root = ExploreFilter(query = "c", tags = setOf("brunch"))
        var stack: List<Screen> = listOf(Screen.Fiche(here))
        stack = stack + Screen.Liste(ListFilter(tag = "matcha"))
        assertEquals("Matcha", ListFilter(tag = "matcha").title); assertEquals("Outremeuse", ListFilter(quartier = "Outremeuse").title)
        assertEquals(listOf("b", "z"), ListFilter(tag = "matcha").filter.apply(q, monday).map { it.slug })
        assertEquals(listOf("a"), ListFilter(quartier = "Centre").filter.apply(q, monday).map { it.slug })
        stack = stack + Screen.Fiche(CafeRoute("liege", "b"))
        stack = stack.dropLast(1); assertEquals(Screen.Liste(ListFilter(tag = "matcha")), stack.last())
        stack = stack.dropLast(1); assertEquals("retour à la fiche d'où l'on vient", listOf<Screen>(Screen.Fiche(here)), stack)
        assertEquals(ExploreFilter(query = "c", tags = setOf("brunch")), root)
        val pile = listOf(Screen.Fiche(here), Screen.Liste(ListFilter(quartier = "Le Carré")), Screen.Liste(ListFilter(tag = "matcha")))
        assertEquals("la pile se retrouve après la mort du processus", pile, pile.map { it.encode() }.mapNotNull { Screen.decode(it) })
        for (bad in listOf(null, "", "c:liege/../x", "t:neuf", "q:", "x:y")) assertNull("$bad", Screen.decode(bad))
    }

    @Test fun pileEtLiens() {
        // La pile du routeur : ouvrir, pousser, revenir ; jamais deux fois le même écran de suite.
        val a = CafeRoute("liege", "a")
        val b = CafeRoute("liege", "b")
        var path = Pile.open(emptyList(), a)
        assertEquals(listOf<Screen>(Screen.Fiche(a)), path)
        assertEquals("deux touchers rapides : une seule fiche", path, Pile.open(path, a))
        path = Pile.push(path, Screen.Liste(ListFilter(tag = "matcha")))
        assertEquals("la même liste poussée deux fois : une seule", path, Pile.push(path, Screen.Liste(ListFilter(tag = "matcha"))))
        path = Pile.open(path, b)
        path = Pile.open(path, a)
        assertEquals("la même fiche plus bas dans la pile n'empêche pas de la rouvrir", 4, path.size)
        path = Pile.back(path); assertEquals(Screen.Fiche(b), path.last())
        path = Pile.back(path); assertEquals(Screen.Liste(ListFilter(tag = "matcha")), path.last())
        path = Pile.back(path); assertEquals(listOf<Screen>(Screen.Fiche(a)), path)
        assertEquals(emptyList<Screen>(), Pile.back(Pile.back(path)))

        // Le même lien reçu deux fois dans la seconde.
        val u = "https://wheres.coffee/fr/carte/"
        assertFalse(WebRetry.isRepeat(null, u, 5_000))
        assertTrue(WebRetry.isRepeat(u to 5_000L, u, 5_400))
        assertFalse("une seconde plus tard : un nouveau lien", WebRetry.isRepeat(u to 5_000L, u, 6_000))
        assertFalse(WebRetry.isRepeat(u to 5_000L, "https://wheres.coffee/fr/passport/", 5_100))
        assertFalse("horloge revenue en arrière : pas un doublon", WebRetry.isRepeat(u to 5_000L, u, 4_000))
    }

    @Test fun bascules() {
        // Résultat d'une bascule → nouvel état.
        assertEquals("confirmé par le serveur", true, MemberState.afterToggle(false, 200, true))
        assertEquals(false, MemberState.afterToggle(false, 200, false))
        assertNull("réponse perdue : le serveur a peut-être basculé, l'état redevient inconnu", MemberState.afterToggle(false, null, null))
        assertNull(MemberState.afterToggle(true, null, null))
        for (refus in listOf(401, 404, 429, 500)) assertEquals("refus $refus : rien n'a changé là-bas", true, MemberState.afterToggle(true, refus, null))
        assertEquals("200 sans corps lisible (page de connexion suivie) : l'ancienne valeur", false, MemberState.afterToggle(false, 200, null))
        assertEquals("après une réponse perdue, le toucher suivant relit d'abord", MemberState.Tap.READ, MemberState.heartTap(MemberState.afterToggle(true, null, null)))
        assertEquals(MemberState.Tap.READ, MemberState.bookmarkTap(true, MemberState.afterToggle(true, null, null)))

        // Garde d'époque : une lecture partie avant une bascule n'écrit pas après.
        assertTrue("rien n'a bougé : la lecture écrit", MemberState.mayWrite(3, 3, sending = false, own = false))
        assertFalse("une bascule est partie depuis", MemberState.mayWrite(3, 4, sending = false, own = false))
        assertFalse("envoi en cours", MemberState.mayWrite(3, 3, sending = true, own = false))
        assertTrue("la lecture de la bascule elle-même", MemberState.mayWrite(3, 3, sending = true, own = true))
    }

    @Test fun membre() {
        // État du membre lu sur le site : cœurs, signet, connexion. Rien de présumé quand une route manque.
        val member = MemberState.of("a", JSONObject("""{"counts":{"a":5},"liked":["a"]}"""), JSONObject("""{"signedIn":true,"favorites":["a","b"]}"""))
        assertEquals(MemberState(5, true, true, true), member)
        val guest = MemberState.of("a", JSONObject("""{"counts":{},"liked":[]}"""), JSONObject("""{"signedIn":false,"favorites":[]}"""))
        assertEquals(MemberState(0, false, false, null), guest)
        val old = MemberState.of("a", JSONObject("""{"counts":{"a":2},"liked":[]}"""), null)
        assertEquals("route des signets absente (404) : état inconnu", MemberState(2, false, null, null), old)
        assertEquals(false, MemberState.of("a", null, JSONObject("""{"signedIn":true,"favorites":[]}""")).favorite)
        assertEquals("une réponse abîmée ne présume rien", MemberState(0, false, null, null), MemberState.of("a", JSONObject("""{"counts":"x","liked":7}"""), JSONObject("""{"signedIn":"oui"}""")))
        assertEquals(MemberState.Tap.SIGN_IN, MemberState.bookmarkTap(false, null)); assertEquals(MemberState.Tap.TOGGLE, MemberState.bookmarkTap(true, true))
        assertEquals("état inconnu : on relit avant de basculer", MemberState.Tap.READ, MemberState.bookmarkTap(null, null))
        assertEquals(MemberState.Tap.READ, MemberState.bookmarkTap(true, null))
        assertEquals(MemberState.Tap.READ, MemberState.heartTap(null)); assertEquals(MemberState.Tap.TOGGLE, MemberState.heartTap(false))
        assertEquals("sans réponse : pas d'onglet Journal", listOf(FicheTab.INFOS), FicheTab.available(null, old.signedIn == true))
    }

    @Test fun navigationWeb() {
        // Pont ou chargement, rattrapage, fin d'un détour par la connexion.
        fun u(s: String) = "https://wheres.coffee$s"
        val site = "wheres.coffee"
        val offline = "https://localhost/offline.html"
        assertEquals("premier chargement : le pont retient le lien", WebRetry.Delivery.BRIDGE, WebRetry.delivery(true, null, true, false, site))
        assertEquals(WebRetry.Delivery.BRIDGE, WebRetry.delivery(true, u("/fr/explore/"), false, true, site))
        assertEquals("page hors ligne : le pont ne livrerait rien, on charge", WebRetry.Delivery.LOAD, WebRetry.delivery(true, offline, false, true, site))
        assertEquals(WebRetry.Delivery.BRIDGE, WebRetry.delivery(false, u("/fr/explore/"), false, true, site))
        assertEquals(WebRetry.Delivery.LOAD, WebRetry.delivery(false, u("/fr/explore/"), true, false, site))
        assertEquals(WebRetry.Delivery.LOAD, WebRetry.delivery(false, offline, false, true, site))
        assertTrue("le routeur du site n'a pas répondu", WebRetry.shouldReload(u("/fr/carte/"), u("/fr/explore/"), u("/fr/explore/"), false, false))
        assertFalse("un lien du système n'est jamais rejoué", WebRetry.shouldReload(u("/fr/carte/"), u("/fr/explore/"), u("/fr/explore/"), false, true))
        assertFalse("une adresse qui redirige a bougé : on ne la rejoue pas", WebRetry.shouldReload(u("/fr/favorites/"), u("/fr/explore/"), u("/fr/connexion/?next=%2Ffr%2Ffavorites%2F"), false, false))
        assertFalse("jamais sous /api/ : un jeton ne se présente qu'une fois", WebRetry.shouldReload(u("/api/auth/magic-link/verify?token=x"), u("/fr/explore/"), u("/fr/explore/"), false, false))
        assertFalse("chargement en cours", WebRetry.shouldReload(u("/fr/carte/"), u("/fr/explore/"), u("/fr/explore/"), true, false))
        assertFalse(WebRetry.shouldReload(u("/fr/carte/"), u("/fr/explore/"), u("/fr/carte/"), false, false))
        assertTrue(WebRetry.shouldReload(u("/fr/carte/"), null, null, false, false))
        val cafePath = "/fr/belgique/liege/a/"
        assertEquals(WebRetry.SignIn.STAY, WebRetry.signIn("/fr/connexion", cafePath, false)); assertEquals(WebRetry.SignIn.STAY, WebRetry.signIn("/fr/connexion/", cafePath, false))
        assertEquals(WebRetry.SignIn.STAY, WebRetry.signIn("/api/auth/callback/google", cafePath, false))
        assertEquals("connecté : le site revient au café, la fiche native reprend", WebRetry.SignIn.BACK_TO_FICHE, WebRetry.signIn("/fr/belgique/liege/a", cafePath, false))
        assertEquals("retour explicite à la page d'avant", WebRetry.SignIn.BACK_TO_FICHE, WebRetry.signIn("/fr/explore", cafePath, true))
        assertEquals("l'invité renonce et navigue : pas de retour forcé", WebRetry.SignIn.RELEASE, WebRetry.signIn("/fr/passport", cafePath, false))
        assertEquals(WebRetry.SignIn.RELEASE, WebRetry.signIn("/fr/conditions", cafePath, false))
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
