package coffee.wheres.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.webkit.WebView
import androidx.activity.OnBackPressedCallback
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.lifecycleScope
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import coffee.wheres.app.guide.Api
import coffee.wheres.app.guide.Cafe
import coffee.wheres.app.guide.CafeRoute
import coffee.wheres.app.guide.ExploreFilter
import coffee.wheres.app.guide.ExploreStore
import coffee.wheres.app.guide.Images
import coffee.wheres.app.guide.MemberState
import coffee.wheres.app.guide.Perf
import coffee.wheres.app.guide.Pile
import coffee.wheres.app.guide.Screen
import coffee.wheres.app.guide.Site
import coffee.wheres.app.guide.SiteLink
import coffee.wheres.app.guide.StampTarget
import coffee.wheres.app.guide.WebRetry
import com.getcapacitor.BridgeActivity
import com.getcapacitor.JSObject
import com.getcapacitor.PluginCall
import java.security.SecureRandom
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject

/**
 * Qui est à l'écran : Explorer, les fiches et les listes filtrées en natif (Compose), ou la webview Capacitor pour le reste du site
 * (issue 219). Une seule activité, une seule webview gardée vivante avec ses plugins ; la couche Compose est posée par-dessus (MainActivity).
 * Une seule barre à la fois : la barre native avec les écrans natifs, le grain du site avec la webview.
 */
class AppRouter(private val activity: BridgeActivity, saved: Bundle?) {
    enum class Tab(val label: String) { EXPLORE("Explorer"), MAP("Carte"), STAMP("Tampon"), PASSPORT("Passeport"), ME("Moi") }

    /** Les seules routes d'écriture que l'app relaie (src/pages/api/likes.ts, favorites.ts). */
    enum class SiteApi(val path: String) { LIKE("/api/likes/"), FAVORITE("/api/favorites/") }

    val store = ExploreStore(activity.applicationContext)
    private val scope = activity.lifecycleScope
    private val web: WebView get() = activity.bridge.webView

    /** La pile native au-dessus d'Explorer : fiches et listes filtrées, dépilées pas à pas. */
    var path by mutableStateOf(saved?.getStringArrayList("path").orEmpty().mapNotNull { Screen.decode(it) })
        private set
    var filter by mutableStateOf(
        ExploreFilter(
            query = saved?.getString("query").orEmpty(), tags = saved?.getStringArrayList("tags").orEmpty().toSet(),
            openNow = saved?.getBoolean("openNow") == true, quartier = saved?.getString("quartier"),
        ),
    )
    var showsWeb by mutableStateOf(false)
        private set
    /** La webview n'a pas encore l'écran demandé : un voile Crema évite de montrer la page d'avant. */
    var settling by mutableStateOf(false)
        private set
    /** La webview n'est pas sur le site (page hors ligne) : son grain manque, l'app offre le retour. */
    var webLost by mutableStateOf(false)
        private set
    /**
     * Ce que le site a répondu (GET /api/favorites/) : connecté, invité, ou null tant qu'il n'a rien dit. Sert à proposer « Journal »
     * et à savoir où mène le signet. Aucun cookie n'est inspecté.
     */
    var signedIn by mutableStateOf<Boolean?>(null)
        private set
    /** Un message bref au-dessus de la barre basse (une action qui n'a pas abouti), dit aussi à TalkBack. */
    var notice by mutableStateOf<String?>(null)
        private set

    /** La fiche a été ouverte depuis le site : le retour y ramène. */
    private var cameFromWeb = false
    /** Un détour par le site depuis une fiche native (tampon, journal, connexion) : le retour du site rend la fiche. */
    private class Detour(val cafe: Cafe, val from: String?, val endsOnCafe: Boolean)
    private var detour: Detour? = null
    /** L'adresse qui a ouvert chaque fiche : si ce n'était pas un café, la page est rendue au site. */
    private val origin = HashMap<CafeRoute, String>()
    private var target: String? = null
    /** Position dans l'historique de la webview quand elle a pris l'écran : en deçà, le retour rend la main au natif. */
    private var entryIndex = 0
    private var followUntil = 0L
    private var ready = false
    private var loadedOnce = false
    private var lastLink: Pair<String, Long>? = null
    /**
     * Réponses attendues du relais, sous un numéro tiré au hasard par appel : il écarte une réponse devinée ou tardive. Il ne protège pas
     * d'un script de la page elle-même, qui partage le monde où le relais s'exécute : la page du site est déjà dans la frontière de confiance.
     */
    private val pending = HashMap<String, CompletableDeferred<JSONObject?>>()
    private val random = SecureRandom()
    /** La couche Compose, posée par MainActivity. */
    var layer: View? = null

    /** Ce que la mort du processus ne doit pas emporter : filtres, recherche, pile d'écrans. Positions et onglets sont gardés par Compose. */
    fun save() = Bundle().apply {
        putStringArrayList("path", ArrayList(path.map { it.encode() }))
        putString("query", filter.query)
        putStringArrayList("tags", ArrayList(filter.tags))
        putString("quartier", filter.quartier)
        putBoolean("openNow", filter.openNow)
    }

    fun say(text: String) {
        notice = text
        layer?.announceForAccessibility(text)
        scope.launch { delay(3_000); if (notice == text) notice = null }
    }

    /** Une réussite qui ne se voit pas assez (signet ajouté) : dite à TalkBack seulement. */
    fun announce(text: String) { layer?.announceForAccessibility(text) }

    /** Le café d'une fiche, qu'il vienne de la liste ou du détail seul (café hors liste). */
    fun cafe(route: CafeRoute): Cafe? = store.knownDetail(route).let { d -> store.cafe(route)?.merged(d) ?: d?.standalone }

    // MARK: Ce que le système nous envoie

    /**
     * App Links, raccourcis d'icône, notifications. Frontière de confiance : seule une action VIEW portant une adresse du site est lue
     * (SiteLink refuse tout autre hôte, schéma, port ou identifiant), et aucun extra n'est cru. Le pont Capacitor a déjà reçu le même intent
     * (appUrlOpen), et le site refait sa propre vérification d'origine.
     */
    fun open(intent: Intent?) {
        if (intent == null) return
        // Notification locale touchée : le site ouvre sa page (src/scripts/native.ts) ; on le suit dès qu'il a bougé.
        if (intent.hasExtra("LocalNotificationId")) followUntil = SystemClock.uptimeMillis() + 15_000
        if (intent.action != Intent.ACTION_VIEW) return
        val url = intent.dataString ?: return
        val link = SiteLink.parse(url)
        if (link is SiteLink.Outside) return
        // La même adresse reçue deux fois dans la seconde (deux portes du système pour un même lien) : une seule fois.
        val now = SystemClock.uptimeMillis()
        if (WebRetry.isRepeat(lastLink, url, now)) return
        lastLink = url to now
        when (link) {
            is SiteLink.Fiche -> scope.launch {
                store.settled() // seule une fiche attend de savoir si son café est dans le guide
                route(url, fromWeb = false, fromSystem = true)
            }
            else -> route(url, fromWeb = false, fromSystem = true)
        }
    }

    private fun route(url: String, fromWeb: Boolean, fromSystem: Boolean = false) {
        when (val link = SiteLink.parse(url)) {
            is SiteLink.Explore -> {
                link.filter?.let { filter = it }
                cameFromWeb = false
                detour = null
                path = emptyList()
                setWeb(false)
            }
            is SiteLink.Fiche -> {
                val r = link.route
                if (store.cafe(r) != null || store.knownDetail(r) != null || store.cafes.any { it.citySlug == r.city }) {
                    // Dans la liste, ou dans une ville du guide (café fermé pour de bon, lien ancien) : la fiche s'ouvre et montre l'attente
                    // pendant que le détail tranche. S'il n'y a pas de café à cette adresse, la fiche rend la main au site (notACafe).
                    detour = null
                    cameFromWeb = fromWeb && showsWeb
                    origin[r] = url
                    if (path != listOf(Screen.Fiche(r))) path = listOf(Screen.Fiche(r)) // un lien n'empile jamais
                    setWeb(false)
                } else toWeb(url, fromSystem)
            }
            is SiteLink.Web -> toWeb(link.url, fromSystem)
            SiteLink.Outside -> Unit
        }
    }

    private fun toWeb(url: String, fromSystem: Boolean = false) {
        detour = null
        show(url, fromSystem)
    }

    /** Le détail ne connaît pas ce café et la liste non plus : c'était une autre page du site, de même forme. Elle s'ouvre dans la webview. */
    fun notACafe(route: CafeRoute) {
        val url = origin[route] ?: return
        if (path.lastOrNull() != Screen.Fiche(route)) return
        cameFromWeb = false
        path = path.dropLast(1)
        show(url)
    }

    // MARK: Ce que les écrans natifs demandent

    /** Une ligne touchée, dans Explorer ou dans une liste filtrée : la fiche se pose sur la pile. */
    fun openCafe(cafe: Cafe) {
        Perf.mark("tap")
        if (path.isEmpty()) cameFromWeb = false
        path = Pile.open(path, cafe.route) // deux touchers rapides : une seule fiche
    }

    /** Le quartier ou un attribut d'une fiche : la liste de ses cafés, par-dessus la fiche. Les filtres d'Explorer ne bougent pas. */
    fun push(screen: Screen) { path = Pile.push(path, screen) }

    /** Retour d'un cran : l'écran d'avant, puis Explorer, ou le site si la première fiche venait de lui. */
    fun back() {
        path = Pile.back(path)
        if (path.isEmpty() && cameFromWeb) { cameFromWeb = false; show(null) }
    }

    fun backToExplore() {
        detour = null
        cameFromWeb = false
        path = emptyList()
        setWeb(false)
    }

    fun select(tab: Tab) {
        when (tab) {
            Tab.EXPLORE -> { detour = null; cameFromWeb = false; path = emptyList() } // depuis une fiche venue du site aussi : Explorer
            Tab.MAP -> route("${Site.BASE}/fr/carte/", false)
            Tab.PASSPORT -> route("${Site.BASE}/fr/passport/", false)
            Tab.ME -> route("${Site.BASE}/fr/profil/", false)
            Tab.STAMP -> {
                // Sur une fiche, le tampon central est celui de ce café, sans le redemander (même chemin que « Tamponner »). Ailleurs, ou si
                // le café est fermé pour de bon : la feuille « Où es-tu ? » du site (TabBar.astro, bouton [data-stamp]), sinon le raccourci
                // « Je suis sur place », qui existe déjà en icône.
                StampTarget.resolve(path.lastOrNull()) { cafe(it)?.status }?.let(::cafe)?.let { return stamp(it) }
                detour = null
                val scan = "${Site.BASE}/fr/passport/?scan=1"
                if (!onSite()) return show(scan)
                show(null)
                web.evaluateJavascript("(function(){var b=document.querySelector('[data-stamp]');if(!b)return false;b.click();return true})()") { if (it != "true") show(scan) }
            }
        }
    }

    /** « Tamponner » : le parcours du tampon reste celui du site pour ce lot. Son retour ramène à la fiche native. */
    fun stamp(cafe: Cafe) = leave(cafe, "${cafe.url}?tampon=1", endsOnCafe = false)

    /** « Journal » : la vue authentifiée du site, jamais des données privées dans l'API publique. */
    fun journal(cafe: Cafe) = leave(cafe, "${cafe.url}?vue=journal#vues", endsOnCafe = false)

    /** Une action de membre touchée sans session : la connexion du site, qui revient sur la page du café ; l'app rend alors la fiche native. */
    fun signIn(cafe: Cafe) = leave(cafe, "${Site.BASE}/fr/connexion/?next=${Uri.encode(Uri.parse(cafe.url).path)}", endsOnCafe = true)

    private fun leave(cafe: Cafe, url: String, endsOnCafe: Boolean) {
        detour = Detour(cafe, web.url, endsOnCafe)
        show(url)
    }

    /** La liste est à l'écran (ou son échec) : le splash se lève sans attendre le site, et le système date l'affichage complet. */
    fun ready() {
        if (ready) return
        ready = true
        Perf.mark("explore-ready")
        // Le splash appartient au plugin SplashScreen : on lui demande de le lever comme le fait le site (SplashScreen.hide), sans réponse à renvoyer.
        activity.bridge.callPluginMethod("SplashScreen", "hide", object : PluginCall(null, "SplashScreen", PluginCall.CALLBACK_ID_DANGLING, "hide", JSObject()) {
            override fun resolve() {}
            override fun resolve(data: JSObject?) {}
        })
        activity.reportFullyDrawn()
        scope.launch { Images.trim(activity.applicationContext) }
    }

    // MARK: Relais vers le site

    /**
     * Relais explicite tant que l'app n'a pas sa propre session : la requête part de la webview gardée vivante, en même origine, avec la
     * session du site. `body` est le corps d'une fonction asynchrone dont le seul paramètre, `id`, reçoit l'identifiant public du café comme
     * donnée (encodé en JSON, jamais concaténé dans le code). Le relais tourne dans le monde de la page du site, pas dans un monde isolé :
     * il fait ce que la page pourrait faire elle-même, rien de plus. La réponse revient par le canal `wcNative`, limité à l'origine du site
     * et à la page principale, et elle est relue comme une donnée (objet JSON, champs typés) avant usage. L'app ne lit aucun cookie.
     * null : la webview n'est pas sur le site, charge encore, ne sait pas relayer, ou n'a pas répondu en 9 s.
     */
    private suspend fun call(body: String, cafeId: String): JSONObject? {
        if (!relay || !web.url.orEmpty().startsWith("${Site.BASE}/") || web.progress != 100) return null
        val n = java.lang.Long.toHexString(random.nextLong())
        val answer = CompletableDeferred<JSONObject?>()
        pending[n] = answer
        web.evaluateJavascript(
            "(async function(id){$body})(${JSONObject.quote(cafeId)}).then(function(o){window.wcNative.postMessage('re:$n:'+JSON.stringify(o))},function(){window.wcNative.postMessage('re:$n:null')})",
            null,
        )
        return try { withTimeoutOrNull(9_000) { answer.await() } } finally { pending.remove(n) }
    }

    /**
     * Cœurs et signet d'un café, en un aller-retour : GET /api/likes/?ids= et GET /api/favorites/?ids=. Une route qui manque ou échoue
     * laisse sa part inconnue. La réponse dit aussi si quelqu'un est connecté : c'est elle qui ouvre l'onglet « Journal ».
     */
    suspend fun memberState(cafeId: String): MemberState? {
        val out = call(
            "var get=async function(path){try{var r=await fetch(path+'?ids='+encodeURIComponent(id),{headers:{accept:'application/json'},signal:$SIGNAL});return r.ok?await r.json():null}catch(e){return null}};" +
                "var a=await Promise.all([get('/api/likes/'),get('/api/favorites/')]);return{likes:a[0],favorites:a[1]}",
            cafeId,
        ) ?: return null
        val state = MemberState.of(cafeId, out.opt("likes") as? JSONObject, out.opt("favorites") as? JSONObject)
        if (state.signedIn != signedIn) signedIn = state.signedIn
        return state
    }

    /** Une bascule du site (POST, formulaire `cafeId`) : le cœur ou le signet. Le statut, et le corps s'il est du JSON. */
    suspend fun toggle(api: SiteApi, cafeId: String): Pair<Int, JSONObject>? {
        val out = call(
            "var b=new FormData();b.append('cafeId',id);var r=await fetch('${api.path}',{method:'POST',body:b,headers:{accept:'application/json'},signal:$SIGNAL});" +
                "var body={};try{body=await r.json()}catch(e){}return{status:r.status,body:body}",
            cafeId,
        ) ?: return null
        val status = (out.opt("status") as? Number)?.toInt() ?: return null
        return status to (out.opt("body") as? JSONObject ?: JSONObject())
    }

    // MARK: La webview

    private fun setWeb(on: Boolean) {
        // On quitte le site : une feuille restée ouverte (« Où es-tu ? ») ne doit pas attendre, ouverte, le prochain passage.
        if (!on && showsWeb && onSite()) web.evaluateJavascript("document.querySelectorAll(':popover-open').forEach(function(p){try{p.hidePopover()}catch(e){}})", null)
        showsWeb = on
        if (!on) { settling = false; webLost = false }
        // Hors écran, la webview ne dessine rien, ne reçoit aucun toucher et sort de TalkBack ; elle reste chargée, avec ses plugins.
        web.visibility = if (on) View.VISIBLE else View.INVISIBLE
        sync()
        if (on) watchLost()
    }

    private fun settle(on: Boolean) { settling = on; sync() }

    /** Site à l'écran : la couche native s'efface entièrement (ni toucher, ni TalkBack, ni dessin), sauf pour le voile et le bouton de retour. */
    private fun sync() { layer?.visibility = if (showsWeb && !settling && !webLost) View.GONE else View.VISIBLE }

    /** Tant que le site est à l'écran : s'il n'y est plus (page hors ligne embarquée, sans grain), l'app offre « Revenir à Explorer ». */
    private fun watchLost() {
        scope.launch {
            while (showsWeb) {
                val lost = !settling && web.progress == 100 && hostOf(web.url) != Site.HOST
                if (lost != webLost) { webLost = lost; sync() }
                delay(500)
            }
        }
    }

    private fun pathOf(url: String?) = url?.let { runCatching { Uri.parse(it).path }.getOrNull() }
    private fun hostOf(url: String?) = url?.let { runCatching { Uri.parse(it).host }.getOrNull() }
    private fun onSite() = (hostOf(web.url) == Site.HOST && web.progress == 100).also { if (it) loadedOnce = true }

    /** Le routeur du site change d'écran sans recharger (appUrlOpen, src/scripts/native.ts). */
    private fun siteGo(url: String) = activity.bridge.onNewIntent(Intent(Intent.ACTION_VIEW, Uri.parse(url)))

    /**
     * Montre la webview, sur `url` si elle est donnée. `fromSystem` : un lien venu du système (App Link, raccourci). Le pont Capacitor l'a
     * déjà reçu (BridgeActivity.onNewIntent) et le livre au site une seule fois : l'app montre la webview sans naviguer elle-même.
     * Frontière de confiance : la webview de l'app n'ouvre que le site, quelle que soit l'origine du lien.
     */
    private fun show(url: String?, fromSystem: Boolean = false) {
        if (url != null && SiteLink.parse(url) is SiteLink.Outside) return
        entryIndex = web.copyBackForwardList().currentIndex
        val before = web.url
        val loading = web.progress != 100
        onSite()
        setWeb(true)
        if (url == null || before == url) return
        target = url
        settle(true)
        val api = pathOf(url)?.startsWith("/api/") == true // une adresse qui redirige (lien de connexion) : elle n'arrive jamais « sur son chemin »
        // Par le pont (le routeur du site change d'écran sans recharger) ou par un chargement complet : WebRetry.delivery.
        when (WebRetry.delivery(fromSystem, before, loading, loadedOnce, Site.HOST)) {
            WebRetry.Delivery.BRIDGE -> if (!fromSystem) siteGo(url) // un lien du système : le pont l'a déjà
            // Webview ailleurs que sur le site (page hors ligne) : chargement direct. Sauf un lien du système sous /api/ : le pont l'a retenu
            // et le livrera quand le site reviendra ; le charger en plus présenterait deux fois un jeton à usage unique.
            WebRetry.Delivery.LOAD -> if (!(fromSystem && api)) web.loadUrl(url)
        }
        val wanted = pathOf(url)
        scope.launch {
            repeat(25) {
                delay(100)
                if (!settling || target != url) return@launch
                // Arrivée à l'adresse demandée, ou ailleurs si elle redirige (connexion) : le voile se lève.
                // Une connexion demandée alors que la session existe déjà revient aussitôt à la page du café : c'est une arrivée aussi.
                val arrived = pathOf(web.url) == wanted || (web.url != before && (api || detour?.endsOnCafe == true))
                if (arrived && web.progress == 100) { delay(120); landed(); return@launch }
            }
            if (!settling || target != url) return@launch
            // Le routeur du site n'a pas répondu : on charge l'adresse, dans les seuls cas que WebRetry.shouldReload admet.
            if (WebRetry.shouldReload(url, before, web.url, web.progress != 100, fromSystem)) web.loadUrl(url)
            landed()
        }
    }

    /** Le voile se lève : ce que le site a fait pendant qu'il était posé (un retour immédiat au café) est relu maintenant, pas ignoré. */
    private fun landed() {
        settle(false)
        web.url?.let(::webMoved)
    }

    private val backCallback = object : OnBackPressedCallback(true) {
        override fun handleOnBackPressed() {
            when {
                // Explorer : quitter l'app sans la détruire, comme toute activité d'accueil depuis Android 12. (La pile a son propre retour, prédictif.)
                !showsWeb -> if (path.isEmpty()) activity.moveTaskToBack(true) else back()
                // Le site est plus loin que la page où on l'a ouvert : c'est lui qui recule (plugin App, « backButton »).
                !settling && onSite() && web.canGoBack() && web.copyBackForwardList().currentIndex > entryIndex + 1 -> {
                    isEnabled = false
                    activity.onBackPressedDispatcher.onBackPressed()
                    isEnabled = true
                }
                // Retour au natif : Explorer, ou la fiche d'où le détour est parti. Après une connexion, l'état du membre est à relire.
                else -> { if (detour?.endsOnCafe == true) signedIn = null; detour = null; cameFromWeb = false; setWeb(false) }
            }
        }
    }

    private var relay = false

    /** Appelé une fois par MainActivity, le pont créé. */
    fun attach() {
        setWeb(false)
        activity.onBackPressedDispatcher.addCallback(activity, backCallback)
        // La webview cachée part d'Explorer et non de l'accueil, comme sur l'iPhone (CapacitorView.swift) : le guide de première ouverture
        // du site ne s'y prépare pas pour surgir au premier onglet web. Seulement pour l'adresse de série ; une préprod garde la sienne.
        if (activity.bridge.config.serverUrl == "${Site.BASE}/fr/") web.loadUrl("${Site.BASE}/fr/explore/")
        // Sans ces deux capacités (WebView très ancien), les liens du site vers Explorer ou une fiche restent des pages du site, et le cœur
        // comme le signet restent inconnus (ils disent « Impossible pour le moment »).
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER) || !WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) return
        relay = true
        val origins = setOf(Site.BASE)
        WebViewCompat.addWebMessageListener(web, "wcNative", origins) { _, message, origin, isMainFrame, _ ->
            // Frontière de confiance : seule la page principale, seulement le site ; une adresse repasse par SiteLink, une réponse du relais
            // doit porter un numéro en attente et être un objet JSON.
            val data = message.data
            if (!isMainFrame || origin.toString() != Site.BASE || data == null || data.length > 50_000) return@addWebMessageListener
            when {
                data.startsWith("re:") -> {
                    val n = data.substring(3).substringBefore(':')
                    pending[n]?.complete(runCatching { JSONObject(data.substring(4 + n.length)) }.getOrNull())
                }
                data.length > 2_100 -> Unit
                // Aussi quand la webview est hors écran : une notification touchée pendant qu'une fiche native est affichée.
                data.startsWith("go:") -> route(data.substring(3), fromWeb = true)
                data.startsWith("at:") -> webMoved(data.substring(3))
            }
        }
        WebViewCompat.addDocumentStartJavaScript(web, LINK_SCRIPT, origins)
    }

    private fun webMoved(url: String) {
        if (SiteLink.parse(url) is SiteLink.Outside) return
        loadedOnce = true
        val path = pathOf(url).orEmpty()
        if (SystemClock.uptimeMillis() < followUntil && path != "/fr/" && path != "/fr/explore/" && path != "/") {
            followUntil = 0
            return route(url, fromWeb = false)
        }
        val d = detour
        if (showsWeb && d != null) {
            if (settling) return
            val back = url == d.from || path == "/fr/${d.cafe.countrySlug}/${d.cafe.citySlug}/" || path == "/fr/explore/"
            val cafePath = pathOf(d.cafe.url).orEmpty()
            if (d.endsOnCafe) {
                // Connexion demandée depuis la fiche (WebRetry.signIn) : arrivé sur la page du café, la fiche native reprend, et l'état du
                // membre redevient inconnu pour être relu. L'invité qui renonce et navigue ailleurs reste dans le site.
                when (WebRetry.signIn(path, cafePath, back)) {
                    WebRetry.SignIn.STAY -> Unit
                    WebRetry.SignIn.BACK_TO_FICHE -> { detour = null; signedIn = null; setWeb(false) }
                    WebRetry.SignIn.RELEASE -> detour = null
                }
                return
            }
            // Tampon ou journal ouverts depuis la fiche : tant qu'on reste sur la page du café, rien. Le retour du site (page d'avant, page de
            // la ville) ramène à la fiche native ; toute autre destination est une navigation ordinaire dans le site.
            if (path == cafePath) return
            detour = null
            if (back) setWeb(false)
        } else if (!showsWeb) {
            // La webview, hors écran, vient d'ouvrir une fiche (lien reçu par le pont) : la fiche native la remplace.
            val link = SiteLink.parse(url)
            // Si cette fiche est déjà dans la pile, rien : la pile n'est pas réduite à elle.
            if (link is SiteLink.Fiche && store.cafe(link.route) != null && Screen.Fiche(link.route) !in this.path) this.path = listOf(Screen.Fiche(link.route))
        }
    }

    private companion object {
        /** Délai de 8 s côté page quand le WebView le sait (Chrome 103) ; sinon rien : le natif a déjà le sien (9 s). */
        const val SIGNAL = "(window.AbortSignal&&AbortSignal.timeout?AbortSignal.timeout(8000):undefined)"

        /**
         * Injecté au début de chaque document du site. Un lien vers Explorer ou vers la fiche d'un café de la ville du guide, touché dans le
         * site : l'app décide avant le routeur du site (même motif que l'iPhone). Les autres pages, même de forme voisine, les liens avec `?`
         * ou `#` (tampon, scan) et les pages de la ville (`cafes`, `quartier`) suivent leur cours.
         * `at:` dit où en est le site (API Navigation), pour ramener à la fiche native après un détour.
         */
        val LINK_SCRIPT = """(function () {
  if (!window.wcNative || window.top !== window) return;
  var say = function (kind, url) { try { window.wcNative.postMessage(kind + url); } catch (e) {} };
  say('at:', location.href);
  if (window.navigation) window.navigation.addEventListener('currententrychange', function () { say('at:', location.href); });
  document.addEventListener('click', function (e) {
    if (e.defaultPrevented || e.button || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    var a = e.target && e.target.closest && e.target.closest('a[href]');
    if (!a || a.target || a.origin !== 'https://wheres.coffee' || a.hash) return;
    var cafe = !a.search && /^\/fr\/[a-z0-9-]+\/${Api.CITY}\/(?!cafes\/|quartier\/)[a-z0-9-]+\/${'$'}/.test(a.pathname);
    if (!cafe && a.pathname !== '/fr/explore/') return;
    e.preventDefault(); e.stopImmediatePropagation();
    say('go:', a.href);
  }, true);
})();"""
    }
}
