@file:OptIn(ExperimentalMaterial3Api::class)

package coffee.wheres.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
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
import coffee.wheres.app.guide.Envies
import coffee.wheres.app.guide.ExploreFilter
import coffee.wheres.app.guide.ExploreStore
import coffee.wheres.app.guide.Heure
import coffee.wheres.app.guide.ListFilter
import coffee.wheres.app.guide.OpenStatus
import coffee.wheres.app.guide.Site
import java.time.Instant
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Explorer natif : la liste des cafés de la ville, la recherche et les filtres. Rien de présélectionné. */
@Composable
fun ExploreScreen(router: AppRouter, list: LazyListState, bar: BarState, bottom: Dp, modifier: Modifier = Modifier) {
    val store = router.store
    val filter = router.filter
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    // Un écran resté ouvert : « Ouvert » devient « Fermé » à l'heure. Relu aussi au retour au premier plan.
    var now by remember { mutableStateOf(Instant.now()) }
    LaunchedEffect(Unit) { while (true) { delay(60_000); now = Instant.now() } }
    // À l'affichage et à chaque retour dans l'app : l'heure, et la liste si elle a plus de 5 minutes (un café fermé ce matin ne reste pas « Ouvert »).
    LifecycleResumeEffect(Unit) {
        now = Instant.now()
        scope.launch { store.refreshIfOld() }
        onPauseOrDispose {}
    }
    // Liste jamais reçue (lancement sans réseau) : on réessaie seul toutes les cinq secondes, en plus du bouton. Jamais en arrière-plan.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(store.phase, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) { while (store.phase == ExploreStore.Phase.FAILED) { delay(5_000); store.refresh() } }
    }
    var refreshing by remember { mutableStateOf(false) }
    var slow by remember { mutableStateOf(false) } // en deçà d'une demi-seconde, un indicateur ne ferait que clignoter
    LaunchedEffect(Unit) { delay(500); slow = true }
    LaunchedEffect(list.isScrollInProgress) { if (list.isScrollInProgress) focus.clearFocus() } // faire défiler range le clavier

    // Calculés une fois par minute et par liste, pas à chaque ligne qui défile.
    val statuses = remember(store.cafes, now) { store.cafes.associate { it.id to it.status(now) } }
    val shown = remember(store.cafes, filter, now) { filter.apply(store.cafes, now) }
    val envies = remember(store.cafes) { Envies.available(store.cafes) }
    val quartiers = remember(store.cafes) { ExploreFilter.quartiers(store.cafes) }
    val thumb = with(LocalDensity.current) { 76.dp.roundToPx() }

    // Pas d'imePadding : Capacitor réserve déjà la place du clavier sur la fenêtre entière (plugin SystemBars).
    Column(modifier.fillMaxSize().background(T.crema).statusBarsPadding().testTag("wc-explore")) {
        androidx.compose.material3.Text(
            "EXPLORER", Modifier.fillMaxWidth().padding(top = T.s3, bottom = T.s2).semantics { heading() },
            color = T.cobalt, fontSize = 20.sp, fontFamily = T.display, textAlign = TextAlign.Center,
        )
        SearchField(filter.query) { router.filter = filter.copy(query = it.take(80)) }
        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = { scope.launch { refreshing = true; store.refresh(); refreshing = false } },
            modifier = Modifier.weight(1f),
        ) {
            LazyColumn(Modifier.fillMaxSize().nestedScroll(bar.connection), state = list, contentPadding = PaddingValues(bottom = bottom)) {
                if (store.cafes.isNotEmpty()) item(key = "filtres", contentType = "filtres") {
                  Column {
                    if (quartiers.size > 1) ChipRow("Quartiers") {
                        // Un seul quartier à la fois : en toucher un autre le remplace, le retoucher le retire.
                        quartiers.forEach { q -> FilterChip(q, q == filter.quartier) { router.filter = filter.copy(quartier = q.takeIf { it != filter.quartier }) } }
                    }
                    ChipRow("Envies") {
                        FilterChip("Ouvert maintenant", filter.openNow) { router.filter = filter.copy(openNow = !filter.openNow) }
                        envies.forEach { tag -> FilterChip(Envies.label(tag).orEmpty(), tag in filter.tags) { router.filter = filter.copy(tags = filter.tags.toggle(tag)) } }
                    }
                  }
                }
                // Pendant une lecture du site, le bandeau attend son verdict : il ne clignote pas.
                store.staleSince?.takeIf { !store.refreshing }?.let { since -> item(key = "hors-ligne", contentType = "note") { Offline(since) } }
                when {
                    store.cafes.isEmpty() -> item(key = "depart", contentType = "etat") { Starting(store, slow) { scope.launch { store.refresh() } } }
                    shown.isEmpty() -> item(key = "rien", contentType = "etat") {
                        Message("Aucun café ne correspond.", if (filter.openNow) "Aucun n’est ouvert en ce moment avec ces critères." else "Essaie un autre mot ou retire un filtre.", "Tout effacer") { router.filter = ExploreFilter() }
                    }
                    else -> {
                        item(key = "compte", contentType = "note") {
                            Label(ExploreFilter.count(shown.size, store.cafes.size, store.cafes.firstOrNull()?.cityName, !filter.isEmpty), T.foot, T.muted, FontWeight.SemiBold, Modifier.padding(horizontal = T.s4).padding(top = 4.dp, bottom = T.s2).semantics { heading() })
                        }
                        items(shown, key = { it.id }, contentType = { "cafe" }) { cafe ->
                            CafeRow(cafe, statuses[cafe.id] ?: OpenStatus.UNSURE, store.distance(cafe), thumb) { router.openCafe(cafe) }
                        }
                    }
                }
            }
        }
    }
}

private fun Set<String>.toggle(value: String) = if (value in this) this - value else this + value

@Composable
private fun SearchField(query: String, change: (String) -> Unit) {
    val focus = LocalFocusManager.current
    Row(
        Modifier.padding(horizontal = T.s4).padding(bottom = T.s2).fillMaxWidth().heightIn(min = T.tap).clip(CircleShape).background(T.paperHi)
            .border(1.5.dp, T.hairline, CircleShape).padding(start = T.s4, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(T.s2),
    ) {
        Icon(Icons.search, null, Modifier.size(20.dp), T.cobalt)
        BasicTextField(
            query, change, Modifier.weight(1f).padding(vertical = T.s3).semantics { contentDescription = "Rechercher : café, rue, quartier" }.testTag("wc-search"),
            textStyle = TextStyle(color = T.cobalt, fontSize = T.body), singleLine = true, cursorBrush = SolidColor(T.cobalt),
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false, imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
            decorationBox = { field -> Box { if (query.isEmpty()) Label("Café, rue, quartier…", color = T.muted); field() } },
        )
        if (query.isNotEmpty()) Box(Modifier.size(T.tap).clip(CircleShape).clickable(onClickLabel = "Effacer la recherche", role = Role.Button) { change("") }, contentAlignment = Alignment.Center) {
            Icon(Icons.close, "Effacer la recherche", Modifier.size(18.dp), T.cobalt)
        }
    }
}

@Composable
private fun ChipRow(name: String, chips: @Composable () -> Unit) {
    Row(
        Modifier.semantics { contentDescription = name }.horizontalScroll(rememberScrollState()).padding(horizontal = T.s4, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(T.s2),
    ) { chips() }
}

@Composable
private fun Offline(since: Instant) {
    Row(
        Modifier.padding(horizontal = T.s4).padding(top = 4.dp, bottom = T.s2).fillMaxWidth().background(T.miel).padding(T.s3).semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.alert, null, Modifier.size(20.dp), T.cobalt)
        val dated = if (since == ExploreStore.UNKNOWN) "" else " : liste du ${Heure.stamp(since)}"
        Label("Hors ligne$dated${if (dated.isEmpty()) " : les" else ". Les"} horaires ont pu changer. Tire vers le bas pour réessayer.", T.foot, weight = FontWeight.SemiBold)
    }
}

@Composable
private fun Starting(store: ExploreStore, slow: Boolean, retry: () -> Unit) {
    if (store.phase == ExploreStore.Phase.FAILED) Message("La liste n’a pas pu être chargée.", "Vérifie ta connexion, puis réessaie.", "Réessayer", onClick = retry)
    else if (slow) Box(Modifier.fillMaxWidth().padding(top = 80.dp), contentAlignment = Alignment.Center) {
        CircularProgressIndicator(Modifier.semantics { contentDescription = "Chargement des cafés" }, color = T.cobalt)
    }
}

@Composable
fun Message(title: String, body: String, action: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Column(modifier.fillMaxWidth().padding(horizontal = T.s5).padding(top = 56.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(T.s3)) {
        SectionTitle(title, align = TextAlign.Center)
        Label(body, align = TextAlign.Center)
        ActButton(action, Modifier.padding(top = T.s2).widthIn(max = 280.dp).fillMaxWidth(), onClick = onClick)
    }
}

@Composable
internal fun CafeRow(cafe: Cafe, status: OpenStatus, distance: String?, thumbPx: Int, open: () -> Unit) {
    val place = listOfNotNull(cafe.branch, cafe.quartier, distance).filter { it.isNotEmpty() }.joinToString(" · ")
    Column(Modifier.clickable(onClickLabel = "Ouvrir la fiche", role = Role.Button, onClick = open).testTag("wc-row")) {
        Row(Modifier.fillMaxWidth().heightIn(min = T.rowH).padding(horizontal = T.s4, vertical = T.s3), horizontalArrangement = Arrangement.spacedBy(T.s3)) {
            RemoteImage(Site.media(cafe.photo?.thumb ?: cafe.photo?.url), thumbPx, Modifier.size(if (bigText()) 56.dp else 76.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Label(cafe.shortName, weight = FontWeight.SemiBold)
                if (place.isNotEmpty()) Label(place, T.sub, T.muted)
                OpenLine(status)
            }
            Icon(Icons.chevronRight, null, Modifier.padding(top = 4.dp).size(16.dp), T.cobalt)
        }
        Hairline(Modifier.padding(start = T.s4))
    }
}

/**
 * Les cafés d'une envie ou d'un quartier, ouverts depuis une fiche : une liste de résultats avec son titre, posée sur la pile.
 * Les filtres d'Explorer ne sont pas touchés, et le retour rend la fiche d'où l'on vient.
 */
@Composable
fun FilteredListScreen(list: ListFilter, router: AppRouter, bar: BarState, bottom: Dp, modifier: Modifier = Modifier) {
    val store = router.store
    var now by remember { mutableStateOf(Instant.now()) }
    LaunchedEffect(Unit) { while (true) { delay(60_000); now = Instant.now() } }
    val shown = remember(store.cafes, list, now) { list.filter.apply(store.cafes, now) }
    val thumb = with(LocalDensity.current) { 76.dp.roundToPx() }
    val state = rememberLazyListState()
    // Opaque et sourde aux touchers : la fiche d'où l'on vient reste dessous.
    Column(modifier.fillMaxSize().background(T.crema).pointerInput(Unit) {}.statusBarsPadding().testTag("wc-liste")) {
        Row(Modifier.fillMaxWidth().padding(horizontal = T.s3, vertical = T.s2), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(T.tap).clip(CircleShape).clickable(role = Role.Button) { router.back() }, contentAlignment = Alignment.Center) {
                Icon(Icons.arrowLeft, "Retour", Modifier.size(22.dp), T.cobalt)
            }
            ScreenTitle(list.title, Modifier.weight(1f).padding(horizontal = T.s2).semantics { heading() })
            Box(Modifier.size(T.tap)) // le titre reste centré
        }
        LazyColumn(Modifier.fillMaxSize().nestedScroll(bar.connection), state = state, contentPadding = PaddingValues(bottom = bottom)) {
            item(key = "compte", contentType = "note") {
                if (shown.isEmpty()) Label(if (store.cafes.isEmpty()) "La liste n’est pas encore chargée." else "Aucun café ici pour le moment.", align = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = T.s5).padding(top = 56.dp))
                else Label(if (shown.size == 1) "1 café" else "${shown.size} cafés", T.foot, T.muted, FontWeight.SemiBold, Modifier.padding(horizontal = T.s4, vertical = T.s2).semantics { heading() })
            }
            items(shown, key = { it.id }, contentType = { "cafe" }) { cafe ->
                CafeRow(cafe, remember(cafe, now) { cafe.status(now) }, store.distance(cafe), thumb) { router.openCafe(cafe) }
            }
        }
    }
}
