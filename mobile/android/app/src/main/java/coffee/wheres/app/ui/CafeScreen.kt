@file:OptIn(ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)

package coffee.wheres.app.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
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

/**
 * La fiche d'un café, selon l'hybride (docs/design/interface-207-208) : photo bord à bord, bandeau Cobalt, ouverture, deux actions, infos.
 * Elle s'affiche tout de suite avec ce que la liste sait ; le détail (photos, prix, mot de la rédaction, liens) la complète quand il arrive.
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
    // Opaque et sourde aux touchers : Explorer reste dessous, avec sa position.
    Box(modifier.fillMaxSize().background(T.crema).pointerInput(Unit) {}.testTag("wc-fiche")) {
        when {
            cafe != null -> Fiche(cafe, d, status, router, bar, bottom)
            failed -> Message("Fiche introuvable", "Ce café n’est plus dans le guide.", "Revenir à Explorer", Modifier.statusBarsPadding().padding(top = T.tap)) { router.back() }
            else -> CircularProgressIndicator(Modifier.align(Alignment.Center).semantics { contentDescription = "Chargement de la fiche" }, color = T.cobalt)
        }
        Row(Modifier.statusBarsPadding().fillMaxWidth().padding(horizontal = T.s3, vertical = T.s2), horizontalArrangement = Arrangement.SpaceBetween) {
            val context = LocalContext.current
            RoundButton(Icons.arrowLeft, "Retour") { router.back() }
            if (cafe != null) RoundButton(Icons.share, "Partager") { context.share(cafe) }
        }
    }
}

/** `.act-round` : icône seule sur une photo, rond de 48 dp, nom accessible obligatoire. */
@Composable
private fun RoundButton(icon: ImageVector, label: String, onClick: () -> Unit) {
    Box(Modifier.size(T.tap).clip(CircleShape).background(T.paperHi).border(1.5.dp, T.cobalt, CircleShape).clickable(role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) {
        Icon(icon, label, Modifier.size(22.dp), T.cobalt)
    }
}

@Composable
private fun Fiche(cafe: Cafe, d: CafeDetail?, status: OpenStatus?, router: AppRouter, bar: BarState, bottom: Dp) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val shut = cafe.status == "closed" // fermé pour de bon : ni actions ni horaires
    // Avant l'arrivée du détail : la vignette de la liste, déjà en mémoire, pas l'original.
    val photos = remember(cafe.photo, d) { d?.photos.orEmpty().mapNotNull { Site.media(it.large ?: it.url) }.ifEmpty { listOfNotNull(Site.media(cafe.photo?.thumb ?: cafe.photo?.url)) } }
    val hoursSpot = remember { BringIntoViewRequester() }
    DisposableEffect(Unit) { Perf.mark("fiche-ready"); onDispose {} }

    Column(Modifier.fillMaxSize().nestedScroll(bar.connection).verticalScroll(rememberScrollState())) {
        if (photos.isEmpty()) Spacer(Modifier.statusBarsPadding().height(T.tap + T.s4)) else Gallery(photos, cafe)
        Banner(cafe, d, bare = photos.isEmpty())
        Column(Modifier.padding(horizontal = T.s4).padding(top = T.s3, bottom = bottom + T.s5), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Row(
Modifier.fillMaxWidth().heightIn(min = T.tap).then(if (shut) Modifier else Modifier.clickable(onClickLabel = "Voir les horaires", role = Role.Button) { scope.launch { hoursSpot.bringIntoView() } })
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
            Address(cafe)
            Chips(cafe, d)
            // « On y trouve » : les spécialités en liste simple, comme sur la fiche web. Les attributs restent en pastilles.
            d?.found?.takeIf { it.isNotEmpty() }?.let { found -> Block("On y trouve") { Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { found.forEach { Label(it) } } } }
            if (!shut) Hours(cafe, d, Modifier.bringIntoViewRequester(hoursSpot))
            d?.menu?.let { menu -> menu.sections.filter { it.items.isNotEmpty() }.takeIf { it.isNotEmpty() }?.let { Prices(menu, it, d?.priceNote) } }
            d?.description?.let { text -> Block("Le mot de la rédaction") { Label(text) } }
            Links(d)
            val authors = remember(d, cafe.photo) { (d?.photos ?: listOfNotNull(cafe.photo)).mapNotNull { it.author }.distinct().sorted() }
            if (authors.isNotEmpty()) Label("Photos : ${authors.joinToString(", ")}", T.foot, T.muted)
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
private fun Banner(cafe: Cafe, d: CafeDetail?, bare: Boolean) {
    val sticker = d?.stickerUrl
    val kicker = listOfNotNull(d?.branch ?: cafe.branch, cafe.quartier).filter { it.isNotEmpty() }.joinToString(" · ")
    Box(Modifier.fillMaxWidth().background(T.cobalt)) {
        Column(Modifier.padding(horizontal = T.s4, vertical = T.s4).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(T.s2)) {
            // Le nom commence sous le sticker.
            if (kicker.isNotEmpty() || sticker != null) Label(kicker, T.sub, T.crema, FontWeight.SemiBold, Modifier.heightIn(min = if (sticker == null) 0.dp else 30.dp).padding(end = if (sticker == null) 0.dp else 116.dp))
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

@Composable
private fun Chips(cafe: Cafe, d: CafeDetail?) {
    // Les attributs en pastilles ; une envie que l'app ne connaît pas n'est jamais montrée en identifiant brut.
    val labels = remember(cafe.tags, d) { d?.takeIf { it.tags != null }?.attributes ?: cafe.tags.mapNotNull(Envies::label) }
    if (labels.isNotEmpty()) FlowRow(
        Modifier.semantics { contentDescription = "Attributs" }, horizontalArrangement = Arrangement.spacedBy(T.s2), verticalArrangement = Arrangement.spacedBy(T.s2),
    ) { labels.forEach { AttrChip(it) } }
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
