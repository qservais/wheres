@file:OptIn(ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)

package coffee.wheres.app.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.selection.selectable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.selected
import coffee.wheres.app.guide.FicheTab
import coffee.wheres.app.guide.ListFilter
import coffee.wheres.app.guide.MemberState
import coffee.wheres.app.guide.Screen
import kotlinx.coroutines.CoroutineScope
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsTopHeight
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import coffee.wheres.app.AppRouter
import coffee.wheres.app.guide.Cafe
import coffee.wheres.app.guide.CafeDetail
import coffee.wheres.app.guide.CafeRoute
import coffee.wheres.app.guide.Envies
import coffee.wheres.app.guide.ExploreStore
import coffee.wheres.app.guide.Heure
import coffee.wheres.app.guide.OpenStatus
import coffee.wheres.app.guide.Perf
import coffee.wheres.app.guide.Phone
import coffee.wheres.app.guide.Site
import coffee.wheres.app.guide.ZONE
import java.time.Duration
import java.time.Instant
import java.util.Locale
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Cœur et signet d'une fiche : ce que le site a répondu pour ce café, et les bascules. Un état par fiche, jamais partagé avec une autre. */
private class Member(private val router: AppRouter, private val route: CafeRoute, private val scope: CoroutineScope) {
    /** null : pas su (pas encore lu, ou une réponse s'est perdue). Rien n'est présumé, et on relit avant de basculer. */
    var liked by mutableStateOf<Boolean?>(null)
    var likes by mutableStateOf<Int?>(null)
    var favorite by mutableStateOf<Boolean?>(null)
    /** Une requête est partie : le bouton montre l'attente, et le toucher suivant attend sa réponse (pas de double envoi). */
    var sendingLike by mutableStateOf(false)
        private set
    var sendingFavorite by mutableStateOf(false)
        private set
    /** Une époque par bascule : une lecture lancée avant ne peut pas écrire après (MemberState.mayWrite). */
    private var likeEpoch = 0
    private var favoriteEpoch = 0
    private val onScreen get() = router.path.lastOrNull() == Screen.Fiche(route) && !router.showsWeb

    /**
     * Cœurs, le mien, signet et connexion, lus sur le site en un aller-retour. Une part dont la bascule est en cours, ou est partie depuis
     * le début de cette lecture, n'est pas écrasée. `own` : la lecture que fait une bascule elle-même, depuis un état inconnu.
     */
    suspend fun read(own: AppRouter.SiteApi? = null): Boolean {
        val id = router.cafe(route)?.id ?: return false
        val (l, f) = likeEpoch to favoriteEpoch
        val state = router.memberState(id) ?: return false
        if (state.likes != null && MemberState.mayWrite(l, likeEpoch, sendingLike, own == AppRouter.SiteApi.LIKE)) { likes = state.likes; liked = state.liked }
        if (state.signedIn != null && MemberState.mayWrite(f, favoriteEpoch, sendingFavorite, own == AppRouter.SiteApi.FAVORITE)) favorite = state.favorite
        return state.likes != null
    }

    /**
     * Interrupteur du site (POST /api/likes/), ouvert à tous. État inconnu : on le relit d'abord, pour ne pas retirer un cœur qu'on voulait
     * donner. L'affichage change tout de suite ; la réponse le confirme, un refus l'annule, une réponse perdue le rend inconnu ; l'échec se dit.
     */
    fun like(cafe: Cafe) {
        if (sendingLike) return
        sendingLike = true
        scope.launch {
            try {
                if (MemberState.heartTap(liked) == MemberState.Tap.READ) {
                    read(AppRouter.SiteApi.LIKE)
                    if (liked == null) { router.say(FAILED); return@launch }
                }
                val was = liked
                val count = likes
                val now = liked != true
                likeEpoch++
                liked = now
                likes = likes?.let { maxOf(0, it + if (now) 1 else -1) }
                val r = router.toggle(AppRouter.SiteApi.LIKE, cafe.id)
                val on = r?.second?.opt("liked") as? Boolean
                liked = MemberState.afterToggle(was, r?.first, on)
                likes = if (r?.first == 200 && on != null) (r.second.opt("count") as? Number)?.toInt() ?: likes else count
                if (!(r?.first == 200 && on != null)) router.say(FAILED)
            } finally {
                likeEpoch++
                sendingLike = false
            }
            read()
        }
    }

    /**
     * « À visiter » (POST /api/favorites/, réservé aux membres) : un invité va à la connexion, qui revient ici. Pour un membre, une seule
     * bascule depuis un état connu ; inconnu, on le relit d'abord, et s'il le reste on ne touche à rien.
     */
    fun keep(cafe: Cafe) {
        if (sendingFavorite) return
        sendingFavorite = true
        scope.launch {
            try {
                if (MemberState.bookmarkTap(router.signedIn, favorite) == MemberState.Tap.READ) read(AppRouter.SiteApi.FAVORITE)
                when (MemberState.bookmarkTap(router.signedIn, favorite)) {
                    MemberState.Tap.READ -> { router.say(FAILED); return@launch }
                    MemberState.Tap.SIGN_IN -> { if (onScreen) router.signIn(cafe); return@launch }
                    MemberState.Tap.TOGGLE -> Unit
                }
                val was = favorite
                favoriteEpoch++
                favorite = favorite != true
                val r = router.toggle(AppRouter.SiteApi.FAVORITE, cafe.id)
                val on = r?.second?.opt("favorite") as? Boolean
                favorite = MemberState.afterToggle(was, r?.first, on)
                when {
                    r?.first == 200 && on != null -> router.announce(if (on) "Ajouté à « À visiter »" else "Retiré de « À visiter »")
                    // Session perdue : la connexion, si cette fiche est toujours à l'écran. Tout autre échec se dit.
                    r?.first == 401 -> if (onScreen) router.signIn(cafe)
                    else -> router.say(FAILED)
                }
            } finally {
                favoriteEpoch++
                sendingFavorite = false
            }
            read()
        }
    }

    private companion object { const val FAILED = "Impossible pour le moment. Réessaie." }
}

/**
 * La fiche d'un café, selon l'hybride (docs/design/interface-207-208) : photo bord à bord, bandeau Cobalt, ouverture, deux actions,
 * vues « Infos / Les prix / Journal ». Elle s'affiche tout de suite avec ce que la liste sait ; le détail la complète quand il arrive.
 */
@Composable
fun CafeScreen(route: CafeRoute, router: AppRouter, bar: BarState, bottom: Dp, modifier: Modifier = Modifier) {
    val store = router.store
    val scope = rememberCoroutineScope()
    var detail by remember { mutableStateOf(store.knownDetail(route)) }
    /** Le détail ne répond pas : la fiche tient avec la liste, et l'ouverture se dit « à confirmer ». */
    var failed by remember { mutableStateOf(false) }
    /** Le détail a été relu depuis l'ouverture de cet écran : son état vaut d'être montré même s'il vieillit entre deux relectures. */
    var checked by remember { mutableStateOf(false) }
    // La vue choisie et la position : gardées tant que la fiche est dans la pile, donc au retour d'une liste, du site, de l'arrière-plan
    // et après la mort du processus (NativeRoot garde l'état de chaque écran de la pile).
    var tab by rememberSaveable { mutableStateOf(FicheTab.INFOS) }
    val scroll = rememberScrollState()
    val member = remember { Member(router, route, scope) }
    // Après la mort du processus, le détail (et donc la hauteur de la page) arrive après la fiche : la position gardée par Compose serait
    // rabotée. On la garde à part, et on la rend une fois le détail en place.
    var keptScroll by rememberSaveable { mutableIntStateOf(0) }
    LaunchedEffect(detail != null) {
        if (detail == null) return@LaunchedEffect
        if (keptScroll > scroll.value) { repeat(3) { withFrameNanos { } }; scroll.scrollTo(keptScroll) }
        snapshotFlow { scroll.value }.collect { keptScroll = it }
    }

    suspend fun reload() {
        if (!failed && detail?.isStale(Instant.now()) == false) return
        val fresh = store.detail(route)
        if (fresh != null) { detail = fresh; failed = false } else failed = true
        checked = true
        // Ni la liste ni le détail ne connaissent ce café : c'était une autre page du site, de même forme.
        if (failed && detail == null && store.cafe(route) == null && store.phase == ExploreStore.Phase.READY) router.notACafe(route)
    }
    // Un écran resté ouvert : l'état du serveur se relit dès qu'il a deux minutes (generatedAt + 121 s). Jamais en arrière-plan,
    // ni quand le site recouvre la fiche.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(route, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                if (!router.showsWeb) reload()
                val wait = detail?.generatedAt?.let { Duration.between(Instant.now(), it.plusSeconds(121)).toMillis() } ?: 60_000L
                delay(wait.coerceIn(5_000L, 121_000L))
            }
        }
    }
    // Cœur et signet : tant que la fiche existe et que le site n'a pas répondu (la webview peut encore charger). Au retour du site, la
    // fiche est recomposée et relit donc son état.
    LaunchedEffect(route, lifecycle) {
        // Le délai double à chaque essai sans réponse, jusqu'à 30 s ; rien hors du premier plan.
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            var wait = 2_500L
            while (!member.read()) { delay(wait); wait = (wait * 2).coerceAtMost(30_000L) }
        }
    }
    // Retour au premier plan avec un détail périmé : pas d'« Ouvert jusqu’à 18 h » d'avant pendant la relecture (que la boucle ci-dessus relance).
    LifecycleResumeEffect(route) {
        if (failed || detail?.isStale(Instant.now()) != false) checked = false
        onPauseOrDispose {}
    }

    val d = detail
    val cafe = remember(store.cafes, d) { store.cafe(route)?.merged(d) ?: d?.standalone }
    // Sur la fiche, l'ouverture est celle que le serveur calcule (il connaît les jours fériés). Rien tant qu'elle charge, plutôt qu'un état deviné.
    val status = when {
        failed -> OpenStatus.UNSURE
        d == null || (!checked && d.isStale(Instant.now())) -> null
        else -> d?.serverStatus
    }
    // La photo et le bandeau ont quitté le haut de l'écran : la barre prend un fond Crema opaque, et le nom du café.
    val head = remember { mutableIntStateOf(Int.MAX_VALUE) }
    val barPx = with(LocalDensity.current) { (WindowInsets.statusBars.asPaddingValues().calculateTopPadding() + T.tap + T.s4).roundToPx() }
    val past by remember(barPx) { derivedStateOf { scroll.value > head.intValue - barPx } }

    // Opaque et sourde aux touchers : ce qui est dessous garde sa position.
    Box(modifier.fillMaxSize().background(T.crema).pointerInput(Unit) {}.testTag("wc-fiche")) {
        when {
            cafe != null -> Fiche(cafe, d, status, router, bar, bottom, scroll, tab, { head.intValue = it }) { tab = it }
            failed -> Message("Fiche introuvable", "Ce café n’est plus dans le guide.", "Revenir à Explorer", Modifier.statusBarsPadding().padding(top = T.tap)) { router.back() }
            else -> CircularProgressIndicator(Modifier.align(Alignment.Center).semantics { contentDescription = "Chargement de la fiche" }, color = T.cobalt)
        }
        TopBar(cafe, past && cafe != null, member, router)
    }
}

/**
 * La barre du haut. Sur la photo : des ronds Crema lisibles. Dès que la photo est passée : un fond Crema opaque jusqu'en haut de l'écran
 * et le nom du café en titre compact, rien ne se lit dessous. Cœur et signet « À visiter » à côté du partage ; fermé pour de bon : le partage seul.
 */
@Composable
private fun TopBar(cafe: Cafe?, past: Boolean, member: Member, router: AppRouter) {
    val context = LocalContext.current
    Row(
        Modifier.fillMaxWidth().background(if (past) T.crema else Color.Transparent)
            // Opaque, donc sourde aux touchers : rien de ce qu'elle cache (« Tamponner », une pastille) ne répond au travers.
            .then(if (past) Modifier.pointerInput(Unit) {}.testTag("wc-barre-opaque") else Modifier)
            .statusBarsPadding().padding(horizontal = T.s3, vertical = T.s2),
        horizontalArrangement = Arrangement.spacedBy(T.s2), verticalAlignment = Alignment.CenterVertically,
    ) {
        RoundButton(Icons.arrowLeft, "Retour", !past) { router.back() }
        // Le nom est déjà le titre de l'écran pour TalkBack : ici il ne se relit pas.
        if (past && cafe != null) ScreenTitle(cafe.shortName, Modifier.weight(1f).clearAndSetSemantics {}, 16.sp, TextAlign.Start) else Spacer(Modifier.weight(1f))
        if (cafe == null) return@Row
        if (cafe.status != "closed") {
            val likes = member.likes ?: 0
            Row(
                Modifier.heightIn(min = T.tap).widthIn(min = T.tap).disc(!past).alpha(if (member.sendingLike) .45f else 1f) // l'envoi en cours se voit
                    .semantics(mergeDescendants = true) {
                        contentDescription = "J’aime"
                        selected = member.liked == true
                        if (member.sendingLike) stateDescription = "Envoi en cours" else if (member.likes != null) stateDescription = if (likes == 1) "1 cœur" else "$likes cœurs"
                    }
                    .clickable(role = Role.Button) { member.like(cafe) }.padding(horizontal = if (likes > 0) 12.dp else 0.dp).testTag("wc-coeur"),
                horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(if (member.liked == true) Icons.heartFilled else Icons.heart, null, Modifier.size(22.dp), if (member.liked == true) T.tomate else T.cobalt)
                if (likes > 0) Label("$likes", T.sub, weight = FontWeight.Bold)
            }
            Box(
                Modifier.size(T.tap).disc(!past).alpha(if (member.sendingFavorite) .45f else 1f)
                    .semantics(mergeDescendants = true) {
                        contentDescription = "À visiter"
                        selected = member.favorite == true
                        if (member.sendingFavorite) stateDescription = "Envoi en cours" else if (member.favorite == true) stateDescription = "Ajouté"
                    }
                    .clickable(onClickLabel = if (router.signedIn == false) "Te connecter pour l’ajouter" else null, role = Role.Button) { member.keep(cafe) }.testTag("wc-signet"),
                contentAlignment = Alignment.Center,
            ) { Icon(if (member.favorite == true) Icons.bookmarkFilled else Icons.bookmark, null, Modifier.size(22.dp), T.cobalt) }
        }
        RoundButton(Icons.share, "Partager", !past) { context.share(cafe) }
    }
}

/** `.act-round` : le rond Crema d'un bouton posé sur une photo. Sans lui (barre opaque), l'icône seule sur le papier. */
private fun Modifier.disc(on: Boolean) = if (on) clip(CircleShape).background(T.paperHi).border(1.5.dp, T.cobalt, CircleShape) else clip(CircleShape)

/** Icône seule, 48 dp, nom accessible obligatoire. */
@Composable
private fun RoundButton(icon: ImageVector, label: String, disc: Boolean, onClick: () -> Unit) {
    Box(Modifier.size(T.tap).disc(disc).clickable(role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) {
        Icon(icon, label, Modifier.size(22.dp), T.cobalt)
    }
}

@Composable
private fun Fiche(cafe: Cafe, d: CafeDetail?, status: OpenStatus?, router: AppRouter, bar: BarState, bottom: Dp, scroll: ScrollState, tab: FicheTab, onHead: (Int) -> Unit, pick: (FicheTab) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val shut = cafe.status == "closed" // fermé pour de bon : ni actions ni horaires
    // Avant l'arrivée du détail : la vignette de la liste, déjà en mémoire, pas l'original.
    val photos = remember(cafe.photo, d) { d?.photos.orEmpty().mapNotNull { Site.media(it.large ?: it.url) }.ifEmpty { listOfNotNull(Site.media(cafe.photo?.thumb ?: cafe.photo?.url)) } }
    val hoursSpot = remember { BringIntoViewRequester() }
    DisposableEffect(Unit) { Perf.mark("fiche-ready"); onDispose {} }
    val tabs = FicheTab.available(d?.menu, router.signedIn == true && !shut)
    val shown = if (tab in tabs) tab else FicheTab.INFOS

    Column(Modifier.fillMaxSize().nestedScroll(bar.connection).verticalScroll(scroll)) {
        Column(Modifier.onSizeChanged { onHead(it.height) }) {
            if (photos.isEmpty()) Spacer(Modifier.statusBarsPadding().height(T.tap + T.s4)) else Gallery(photos, cafe)
            Banner(cafe, d, bare = photos.isEmpty()) { router.push(Screen.Liste(ListFilter(quartier = it))) }
        }
        Column(Modifier.padding(horizontal = T.s4).padding(top = T.s3, bottom = bottom + T.s5), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Row(
                // Les horaires sont dans « Infos » : on y revient d'abord, puis on défile une fois la vue en place.
                Modifier.fillMaxWidth().heightIn(min = T.tap).then(if (shut) Modifier else Modifier.clickable(onClickLabel = "Voir les horaires", role = Role.Button) { pick(FicheTab.INFOS); scope.launch { delay(150); hoursSpot.bringIntoView() } })
                    .semantics { if (status == null) contentDescription = "Horaires" }, // pendant le chargement : la ligne a quand même un nom
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (status != null) OpenLine(status, Modifier.weight(1f), T.body) else Spacer(Modifier.weight(1f))
                if (!shut) Icon(Icons.chevronDown, null, Modifier.size(18.dp), T.cobalt)
            }
            if (!shut) {
                val go = @Composable { m: Modifier -> ActButton("Y aller", m, Icons.route, hint = "Ouvrir l’itinéraire") { context.directions(cafe) } }
                val stamp = @Composable { m: Modifier -> ActButton("Tamponner", m, Icons.stamp, main = true, hint = "Ouvrir le tampon de ce café") { router.stamp(cafe) } }
                if (bigText()) Column(verticalArrangement = Arrangement.spacedBy(T.s3)) { stamp(Modifier.fillMaxWidth()); go(Modifier.fillMaxWidth()) }
                else Row(horizontalArrangement = Arrangement.spacedBy(T.s3)) { go(Modifier.weight(1f)); stamp(Modifier.weight(1f)) }
            }
            // Une seule vue : pas de sélecteur. Le journal est une page du site, d'où l'on revient ici.
            if (tabs.size > 1) Seg("Vues de la fiche", tabs.map { it to it.label(d?.menu?.priced == true) }, shown, Modifier.testTag("wc-vues")) {
                if (it == FicheTab.JOURNAL) router.journal(cafe) else pick(it)
            }
            val menu = d?.menu
            if (shown == FicheTab.PRIX && menu != null) {
                Prices(menu, menu.sections.filter { it.items.isNotEmpty() }, d?.priceNote)
            } else {
                Address(cafe)
                Chips(cafe, d) { router.push(Screen.Liste(ListFilter(tag = it))) }
                // « On y trouve » : les spécialités en liste simple, comme sur la fiche web. Les attributs restent en pastilles.
                d?.found?.takeIf { it.isNotEmpty() }?.let { found -> Block("On y trouve") { Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { found.forEach { Label(it) } } } }
                if (!shut) Hours(cafe, d, Modifier.bringIntoViewRequester(hoursSpot))
                d?.description?.let { text -> Block("Le mot de la rédaction") { Label(text) } }
                Links(d)
                val authors = remember(d, cafe.photo) { (d?.photos ?: listOfNotNull(cafe.photo)).mapNotNull { it.author }.distinct().sorted() }
                if (authors.isNotEmpty()) Label("Photos : ${authors.joinToString(", ")}", T.foot, T.muted)
            }
        }
    }
}

// MARK: En-tête

@Composable
private fun Gallery(photos: List<String>, cafe: Cafe) {
    val pager = rememberPagerState { photos.size }
    val px = with(LocalDensity.current) { LocalConfiguration.current.screenWidthDp.dp.roundToPx() }
    Box(
        Modifier.fillMaxWidth().aspectRatio(1.15f).semantics {
            contentDescription = "Photos de ${cafe.shortName}"
            if (photos.size > 1) stateDescription = "${pager.currentPage + 1} sur ${photos.size}"
        },
    ) {
        HorizontalPager(pager, Modifier.fillMaxSize(), key = { it }) { RemoteImage(photos[it], px, Modifier.fillMaxSize()) }
        // Les icônes de la barre d'état restent lisibles sur une photo sombre.
        Box(Modifier.fillMaxWidth().windowInsetsTopHeight(WindowInsets.statusBars).background(Brush.verticalGradient(listOf(T.crema.copy(alpha = .8f), Color.Transparent))))
        if (photos.size > 1) Label(
            "${pager.currentPage + 1} / ${photos.size}", T.foot, T.crema, FontWeight.Bold,
            Modifier.align(Alignment.BottomStart).padding(T.s3).clip(CircleShape).background(T.espresso.copy(alpha = .75f)).padding(horizontal = T.s3, vertical = 6.dp),
        )
    }
}

@Composable
private fun Banner(cafe: Cafe, d: CafeDetail?, bare: Boolean, openQuartier: (String) -> Unit) {
    val sticker = d?.stickerUrl
    val branch = (d?.branch ?: cafe.branch)?.takeIf { it.isNotEmpty() }
    val quartier = cafe.quartier?.takeIf { it.isNotEmpty() }
    Box(Modifier.fillMaxWidth().background(T.cobalt)) {
        Column(Modifier.padding(horizontal = T.s4, vertical = T.s4), verticalArrangement = Arrangement.spacedBy(T.s2)) {
            if (branch != null || quartier != null || sticker != null) {
                // Le nom commence sous le sticker. Très grand texte : l'antenne et le quartier l'un sous l'autre.
                val place = Modifier.heightIn(min = if (sticker == null) 0.dp else 30.dp).padding(end = if (sticker == null) 0.dp else 116.dp)
                val parts = @Composable {
                    if (branch != null) Label(if (quartier == null || bigText()) branch else "$branch ·", T.sub, T.crema, FontWeight.SemiBold)
                    // Le quartier mène à ses cafés : une liste posée sur la pile, d'où l'on revient à cette fiche. Sans soulignement, avec un chevron.
                    if (quartier != null) Row(
                        Modifier.heightIn(min = T.tap).testTag("wc-quartier").clickable(onClickLabel = "Afficher les cafés du quartier", role = Role.Button) { openQuartier(quartier) }
                            .clearAndSetSemantics { contentDescription = "Quartier : $quartier" },
                        horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Label(quartier, T.sub, T.crema, FontWeight.SemiBold)
                        Icon(Icons.chevronRight, null, Modifier.size(14.dp), T.crema)
                    }
                }
                if (bigText()) Column(place) { parts() } else Row(place, horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { parts() }
            }
            androidx.compose.material3.Text(
                (d?.shortName ?: cafe.shortName).uppercase(Locale.FRENCH), Modifier.semantics { heading() },
                color = T.crema, fontSize = 30.sp, lineHeight = 36.sp, fontFamily = T.display,
            )
        }
        // Sticker du café partenaire : à cheval sur la photo et le bandeau. Décoratif, proportions et transparence gardées.
        if (sticker != null) RemoteImage(
            sticker, with(LocalDensity.current) { 104.dp.roundToPx() },
            Modifier.align(Alignment.TopEnd).offset(x = -T.s4, y = if (bare) 0.dp else (-52).dp).size(104.dp), ContentScale.Fit, placeholder = false,
        )
    }
}

// MARK: Actions

/** « Y aller » : l'app de cartes du téléphone (geo:), à défaut Google Maps dans le navigateur. Aucune permission. */
private fun Context.directions(cafe: Cafe) {
    val place = "${cafe.lat},${cafe.lon}"
    view("geo:0,0?q=$place(${Uri.encode(cafe.shortName)})") || view("https://www.google.com/maps/dir/?api=1&destination=$place")
}

/** Un lien sortant n'ouvre qu'une autre app, jamais un composant de la nôtre. Faux si aucune app ne le prend. */
private fun Context.view(url: String, action: String = Intent.ACTION_VIEW): Boolean =
    runCatching { startActivity(Intent(action, Uri.parse(url))) }.isSuccess

private fun Context.share(cafe: Cafe) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, cafe.url).putExtra(Intent.EXTRA_TITLE, cafe.shortName)
    runCatching { startActivity(Intent.createChooser(send, null)) }
}

@Composable
private fun Address(cafe: Cafe) {
    val city = listOfNotNull(cafe.postalCode, cafe.cityName).joinToString(" ")
    Row(
        Modifier.heightIn(min = T.tap).clearAndSetSemantics { contentDescription = "Adresse : ${cafe.address}, $city" },
        horizontalArrangement = Arrangement.spacedBy(T.s3), verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.pin, null, Modifier.size(T.icon), T.cobalt)
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Label(cafe.address, weight = FontWeight.Bold)
            Label(listOfNotNull(cafe.quartier, city).filter { it.isNotEmpty() }.joinToString(", "), T.sub, T.muted)
        }
    }
}

/** Les attributs en pastilles. Une envie que l'app sait filtrer mène à ses cafés ; une autre reste une étiquette. */
@Composable
private fun Chips(cafe: Cafe, d: CafeDetail?, openTag: (String) -> Unit) {
    val items: List<Pair<String?, String>> = remember(cafe.tags, d) {
        d?.tags?.mapNotNull { t -> (t.label ?: t.tag?.let(Envies::label))?.let { t.tag to it } } ?: cafe.tags.mapNotNull { t -> Envies.label(t)?.let { t to it } }
    }
    if (items.isNotEmpty()) FlowRow(
        Modifier.semantics { contentDescription = "Attributs" }, horizontalArrangement = Arrangement.spacedBy(T.s2), verticalArrangement = Arrangement.spacedBy(T.s2),
    ) {
        items.forEach { (tag, label) ->
            if (tag != null && Envies.label(tag) != null) AttrChip(label, "Afficher les cafés de cette envie") { openTag(tag) } else AttrChip(label)
        }
    }
}

// MARK: Horaires, prix, liens

@Composable
private fun Block(title: String, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(T.s3)) {
        Hairline()
        SectionTitle(title, Modifier.padding(top = T.s2))
        content()
    }
}

/** Deux colonnes, lues d'un trait par TalkBack ; empilées quand le texte est très agrandi. */
@Composable
private fun Line(left: String, right: String, strong: Boolean = false) {
    val weight = if (strong) FontWeight.Bold else FontWeight.Normal
    val spoken = Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "$left : ${right.replace("–", " à ")}" }
    if (bigText()) Column(spoken) { Label(left, weight = FontWeight.Bold); Label(right, weight = weight) }
    else Row(spoken, horizontalArrangement = Arrangement.spacedBy(T.s3)) { Label(left, weight = weight, modifier = Modifier.weight(1f)); Label(right, weight = weight, align = TextAlign.End) }
}

private fun String.cap() = replaceFirstChar { it.titlecase(Locale.FRENCH) }

@Composable
private fun Hours(cafe: Cafe, d: CafeDetail?, modifier: Modifier) {
    val now = Instant.now()
    val today = Heure.weekday(now.atZone(ZONE).toLocalDate())
    val week = cafe.week
    val days = cafe.specialDays(now)
    Block("Horaires", modifier) {
        if (week.isEmpty()) Label("Horaires à confirmer : vérifie auprès du café avant de partir.")
        else Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            week.forEachIndexed { i, (day, text) -> Line(day.cap() + if (i == today) " (aujourd’hui)" else "", text, strong = i == today) }
        }
        if (days.isNotEmpty()) {
            Label("Jours particuliers", weight = FontWeight.Bold, modifier = Modifier.padding(top = T.s2).semantics { heading() })
            // Panneau à bords nets.
            Column(Modifier.fillMaxWidth().background(T.miel).padding(T.s3), verticalArrangement = Arrangement.spacedBy(10.dp)) { days.forEach { (day, text) -> Line(day.cap(), text) } }
        }
        d?.hoursVerifiedAt?.take(10)?.let(Heure::date)?.let { Label("Horaires vérifiés le ${Heure.dayMonth(it)}.", T.foot, T.muted) }
    }
}

@Composable
private fun Prices(menu: CafeDetail.Menu, sections: List<CafeDetail.Section>, note: String?) {
    Block(if (menu.priced) "Les prix" else "Au menu") {
        sections.forEach { section ->
            Column(Modifier.padding(bottom = 4.dp), verticalArrangement = Arrangement.spacedBy(T.s2)) {
                section.name?.let { Label(it, weight = FontWeight.Bold, modifier = Modifier.semantics { heading() }) }
                section.detail?.let { Label(it, T.foot, T.muted) }
                section.items.forEach { item ->
                    Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        if (item.price != null) Line(item.name.orEmpty(), item.price) else Label(item.name.orEmpty())
                        item.note?.let { Label(it, T.foot, T.muted) }
                    }
                }
            }
        }
        val notes = listOfNotNull(if (menu.delivery) "Prix en livraison." else null, note).joinToString(" ")
        if (notes.isNotEmpty()) Label(notes, T.foot, T.muted)
    }
}

@Composable
private fun Links(d: CafeDetail?) {
    val context = LocalContext.current
    // Un lien du contrat n'ouvre qu'une page web ou le composeur du téléphone : rien d'autre ne sort de la fiche.
    fun web(s: String?) = s?.takeIf { it.startsWith("https://") || it.startsWith("http://") }
    val l = d?.links
    val phone = l?.phone?.filter { it.isDigit() || it == '+' }?.takeIf { it.isNotEmpty() }
    val rows = listOfNotNull(
        web(l?.website)?.let { Triple("Site du café", Icons.website, it) },
        web(l?.instagram)?.let { Triple("Instagram", Icons.instagram, it) },
        web(l?.facebook)?.let { Triple("Facebook", Icons.facebook, it) },
        phone?.let { Triple("Appeler le ${Phone.label(l?.phone.orEmpty())}", Icons.phone, "tel:$it") },
    )
    if (rows.isNotEmpty()) Block("Liens") {
        Column {
            rows.forEach { (title, icon, url) ->
                Row(
                    Modifier.fillMaxWidth().heightIn(min = T.rowH).clickable(role = Role.Button) { context.view(url, if (url.startsWith("tel:")) Intent.ACTION_DIAL else Intent.ACTION_VIEW) },
                    horizontalArrangement = Arrangement.spacedBy(T.s3), verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(icon, null, Modifier.size(T.icon), T.cobalt)
                    Label(title, weight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    Icon(Icons.arrowUpRight, null, Modifier.size(16.dp), T.cobalt)
                }
                Hairline()
            }
        }
    }
}
