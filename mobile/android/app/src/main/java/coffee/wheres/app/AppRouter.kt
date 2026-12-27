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
import coffee.wheres.app.guide.Perf
import coffee.wheres.app.guide.Site
import coffee.wheres.app.guide.SiteLink
import com.getcapacitor.BridgeActivity
import com.getcapacitor.JSObject
import com.getcapacitor.PluginCall
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Qui est à l'écran : Explorer et la fiche en natif (Compose), ou la webview Capacitor pour le reste du site (issue 219, premier lot).
 * Une seule activité, une seule webview gardée vivante avec ses plugins ; la couche Compose est posée par-dessus (MainActivity).
 * Une seule barre à la fois : la barre native avec les écrans natifs, le grain du site avec la webview.
 */
class AppRouter(private val activity: BridgeActivity, saved: Bundle?) {
    enum class Tab(val label: String) { EXPLORE("Explorer"), MAP("Carte"), STAMP("Tampon"), PASSPORT("Passeport"), ME("Moi") }

    val store = ExploreStore(activity.applicationContext)
    private val scope = activity.lifecycleScope
    private val web: WebView get() = activity.bridge.webView

    var path by mutableStateOf(saved?.getStringArrayList("path").orEmpty().mapNotNull { CafeRoute.parse(it) })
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

    /** La fiche a été ouverte depuis le site : le retour y ramène. */
    private var cameFromWeb = false
    /** « Tamponner » ouvert depuis la fiche native : le café, et où était le site avant. */
    private var stamping: Pair<Cafe, String?>? = null
    /** L'adresse qui a ouvert chaque fiche : si ce n'était pas un café, la page est rendue au site. */
    private val origin = HashMap<CafeRoute, String>()
    private var target: String? = null
    /** Position dans l'historique de la webview quand elle a pris l'écran : en deçà, le retour rend la main au natif. */
    private var entryIndex = 0
    private var followUntil = 0L
    private var ready = false
    /** La couche Compose, posée par MainActivity. */
    var layer: View? = null

    /** Ce que la mort du processus ne doit pas emporter : filtres, recherche, fiche ouverte. La position de la liste est gardée par Compose. */
    fun save() = Bundle().apply {
        putStringArrayList("path", ArrayList(path.map { it.toString() }))
        putString("query", filter.query)
        putStringArrayList("tags", ArrayList(filter.tags))
        putString("quartier", filter.quartier)
        putBoolean("openNow", filter.openNow)
    }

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
        when (SiteLink.parse(url)) {
            SiteLink.Outside -> return
            // Une page du site : le pont l'a déjà livrée au site (appUrlOpen, gardé pour un lancement à froid). On montre seulement la webview :
            // la charger nous-mêmes rejouerait l'adresse, et un lien de connexion ne sert qu'une fois.
            is SiteLink.Web -> { stamping = null; show(url, deliver = false) }
            is SiteLink.Explore -> route(url, fromWeb = false)
            is SiteLink.Fiche -> scope.launch {
                store.settled() // seule une fiche attend de savoir si son café est dans le guide
                route(url, fromWeb = false)
            }
        }
    }

    private fun route(url: String, fromWeb: Boolean) {
        when (val link = SiteLink.parse(url)) {
            is SiteLink.Explore -> {
                link.filter?.let { filter = it }
                cameFromWeb = false
                stamping = null
                path = emptyList()
                setWeb(false)
            }
            is SiteLink.Fiche -> {
                val r = link.route
                if (store.cafe(r) != null || store.knownDetail(r) != null || store.cafes.any { it.citySlug == r.city }) {
                    // Dans la liste, ou dans une ville du guide (café fermé pour de bon, lien ancien) : la fiche s'ouvre et montre l'attente
                    // pendant que le détail tranche. S'il n'y a pas de café à cette adresse, la fiche rend la main au site (notACafe).
                    stamping = null
                    cameFromWeb = fromWeb && showsWeb
                    origin[r] = url
                    if (path != listOf(r)) path = listOf(r) // jamais deux fiches empilées
                    setWeb(false)
                } else toWeb(url)
            }
            is SiteLink.Web -> toWeb(link.url)
            SiteLink.Outside -> Unit
        }
    }

    private fun toWeb(url: String) {
        stamping = null
        show(url)
    }

    /** Le détail ne connaît pas ce café et la liste non plus : c'était une autre page du site, de même forme. Elle s'ouvre dans la webview. */
    fun notACafe(route: CafeRoute) {
        val url = origin[route] ?: return
        if (path.lastOrNull() != route) return
        cameFromWeb = false
        path = emptyList()
        show(url)
    }

    // MARK: Ce que les écrans natifs demandent

    fun openCafe(cafe: Cafe) {
        Perf.mark("tap")
        cameFromWeb = false
        path = listOf(cafe.route)
    }

    /** Retour depuis la fiche : Explorer, ou le site si la fiche venait de lui. */
    fun back() {
        path = emptyList()
        if (cameFromWeb) { cameFromWeb = false; show(null) }
    }

    fun backToExplore() {
        stamping = null
        cameFromWeb = false
        path = emptyList()
        setWeb(false)
    }

    fun select(tab: Tab) {
        when (tab) {
            Tab.EXPLORE -> { stamping = null; cameFromWeb = false; path = emptyList() } // depuis une fiche venue du site aussi : Explorer
            Tab.MAP -> route("${Site.BASE}/fr/carte/", false)
            Tab.PASSPORT -> route("${Site.BASE}/fr/passport/", false)
            Tab.ME -> route("${Site.BASE}/fr/profil/", false)
            Tab.STAMP -> {
                // Le tampon central du site ouvre la feuille « Où es-tu ? » (TabBar.astro, bouton [data-stamp]) : on touche ce bouton-là.
                // Page sans ce bouton, ou hors ligne : le raccourci « Je suis sur place », qui existe déjà en icône.
                stamping = null
                val scan = "${Site.BASE}/fr/passport/?scan=1"
                if (!onSite()) return show(scan)
                show(null)
                web.evaluateJavascript("(function(){var b=document.querySelector('[data-stamp]');if(!b)return false;b.click();return true})()") { if (it != "true") show(scan) }
            }
        }
    }

    /** « Tamponner » : le parcours du tampon reste celui du site pour ce lot. Son retour ramène à la fiche native. */
    fun stamp(cafe: Cafe) {
        stamping = cafe to web.url
        show("${cafe.url}?tampon=1")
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
    private fun onSite() = hostOf(web.url) == Site.HOST && web.progress == 100

    /** Le routeur du site change d'écran sans recharger (appUrlOpen, src/scripts/native.ts). */
    private fun siteGo(url: String) = activity.bridge.onNewIntent(Intent(Intent.ACTION_VIEW, Uri.parse(url)))

    /**
     * Montre la webview, sur `url` si elle est donnée. `deliver` faux : le pont Capacitor a déjà porté cette adresse au site (intent du système).
     * Frontière de confiance : la webview de l'app n'ouvre que le site, quelle que soit l'origine du lien.
     */
    private fun show(url: String?, deliver: Boolean = true) {
        if (url != null && SiteLink.parse(url) is SiteLink.Outside) return
        entryIndex = web.copyBackForwardList().currentIndex
        setWeb(true)
        val before = web.url
        if (url == null || before == url) return
        target = url
        settle(true)
        if (deliver) { if (onSite()) siteGo(url) else web.loadUrl(url) }
        val wanted = pathOf(url)
        val api = wanted?.startsWith("/api/") == true // une adresse qui redirige (lien de connexion) : elle n'arrive jamais « sur son chemin »
        scope.launch {
            repeat(25) {
                delay(100)
                if (!settling || target != url) return@launch
                val arrived = if (api) web.url != before else pathOf(web.url) == wanted
                if (arrived && web.progress == 100) { delay(120); settle(false); return@launch }
            }
            if (!settling || target != url) return@launch
            // Le routeur du site n'a pas répondu : chargement complet. Seulement si rien n'a bougé depuis l'appel, et jamais pour une adresse
            // de /api/ : la rejouer consommerait deux fois un lien à usage unique.
            if (deliver && !api && web.url == before && web.progress == 100) web.loadUrl(url)
            settle(false)
        }
    }

    private val backCallback = object : OnBackPressedCallback(true) {
        override fun handleOnBackPressed() {
            when {
                // Explorer : quitter l'app sans la détruire, comme toute activité d'accueil depuis Android 12. (La fiche a son propre retour, prédictif.)
                !showsWeb -> if (path.isEmpty()) activity.moveTaskToBack(true) else back()
                // Le site est plus loin que la page où on l'a ouvert : c'est lui qui recule (plugin App, « backButton »).
                !settling && onSite() && web.canGoBack() && web.copyBackForwardList().currentIndex > entryIndex + 1 -> {
                    isEnabled = false
                    activity.onBackPressedDispatcher.onBackPressed()
                    isEnabled = true
                }
                else -> { stamping = null; cameFromWeb = false; setWeb(false) } // retour au natif : Explorer, ou la fiche d'où « Tamponner » est parti
            }
        }
    }

    /** Appelé une fois par MainActivity, le pont créé. */
    fun attach() {
        setWeb(false)
        activity.onBackPressedDispatcher.addCallback(activity, backCallback)
        // La webview cachée part d'Explorer et non de l'accueil, comme sur l'iPhone (CapacitorView.swift) : le guide de première ouverture
        // du site ne s'y prépare pas pour surgir au premier onglet web. Seulement pour l'adresse de série ; une préprod garde la sienne.
        if (activity.bridge.config.serverUrl == "${Site.BASE}/fr/") web.loadUrl("${Site.BASE}/fr/explore/")
        // Sans ces deux capacités (WebView très ancien), les liens du site vers Explorer ou une fiche restent des pages du site.
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER) || !WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) return
        val origins = setOf(Site.BASE)
        WebViewCompat.addWebMessageListener(web, "wcNative", origins) { _, message, origin, isMainFrame, _ ->
            // Frontière de confiance : seule la page principale, seulement le site, et l'adresse repasse par SiteLink.
            val data = message.data
            if (!isMainFrame || origin.toString() != Site.BASE || data == null || data.length > 2100) return@addWebMessageListener
            when {
                // Aussi quand la webview est hors écran : une notification touchée pendant qu'une fiche native est affichée.
                data.startsWith("go:") -> route(data.substring(3), fromWeb = true)
                data.startsWith("at:") -> webMoved(data.substring(3))
            }
        }
        WebViewCompat.addDocumentStartJavaScript(web, LINK_SCRIPT, origins)
    }

    private fun webMoved(url: String) {
        if (SiteLink.parse(url) is SiteLink.Outside) return
        val path = pathOf(url)
        if (SystemClock.uptimeMillis() < followUntil && path != "/fr/" && path != "/fr/explore/" && path != "/") {
            followUntil = 0
            return route(url, fromWeb = false)
        }
        val s = stamping
        if (showsWeb && s != null) {
            // Tampon ouvert depuis la fiche native : tant qu'on reste sur la page du café, rien. Le retour du site (page d'avant, ou page de la
            // ville) ramène à la fiche native ; toute autre destination est une navigation ordinaire dans le site.
            if (settling || path == pathOf(s.first.url)) return
            stamping = null
            if (url == s.second || path == "/fr/${s.first.countrySlug}/${s.first.citySlug}/" || path == "/fr/explore/") setWeb(false)
        } else if (!showsWeb) {
            // La webview, hors écran, vient d'ouvrir une fiche (lien reçu par le pont) : la fiche native la remplace.
            val link = SiteLink.parse(url)
            if (link is SiteLink.Fiche && store.cafe(link.route) != null && this.path != listOf(link.route)) this.path = listOf(link.route)
        }
    }

    private companion object {
        /**
         * Injecté au début de chaque document du site. Un lien vers Explorer ou vers la fiche d'un café de la ville du guide, touché dans le
         * site : l'app décide avant le routeur du site (même motif que l'iPhone). Les autres pages, même de forme voisine, les liens avec `?`
         * ou `#` (tampon, scan) et les pages de la ville (`cafes`, `quartier`) suivent leur cours.
         * `at:` dit où en est le site (API Navigation), pour ramener à la fiche native après un tampon.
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
