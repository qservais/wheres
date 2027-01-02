package coffee.wheres.app.ui

import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import coffee.wheres.app.AppRouter
import coffee.wheres.app.guide.ExploreStore
import coffee.wheres.app.guide.Grain
import coffee.wheres.app.guide.Screen
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.delay

/**
 * Le grain du site, en natif : la barre se replie quand on descend franchement, se rouvre dès qu'on remonte un peu, en haut de page
 * ou au toucher (mêmes seuils que TabBar.astro : 40 px pour replier, 12 pour rouvrir).
 */
class BarState {
    var collapsed by mutableStateOf(false)
        private set
    private val grain = Grain() // les seuils, prouvés en JVM (GuideTest)
    private var y = 0.0 // défilement de l'écran courant, en dp, suivi à partir de ce que la liste consomme
    var density = 1f
    /** Une saisie est en cours : rien ne se replie. */
    var held = false
    val connection = object : NestedScrollConnection {
        override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
            if (consumed.y == 0f) return Offset.Zero
            y = maxOf(0.0, y - consumed.y / density)
            grain.scrolled(y, Double.MAX_VALUE, held)
            collapsed = grain.collapsed
            return Offset.Zero
        }
    }

    /** Nouvel écran, haut de liste ou grain touché : la barre est ouverte, et le suivi repart de `at`. */
    fun open(at: Double = y) { y = at; grain.open(); collapsed = false }
}

/** Explorer, la pile d'écrans par-dessus (fiches, listes filtrées), la barre basse native. Dès que le site est à l'écran, cette couche s'efface (AppRouter). */
@OptIn(ExperimentalComposeUiApi::class, ExperimentalLayoutApi::class)
@Composable
fun NativeRoot(router: AppRouter) {
    WcTheme {
        val list = rememberLazyListState() // gardée par Compose : la liste retrouve sa place au retour de la fiche et après une recréation
        // L'état de chaque écran de la pile (onglet, position) : gardé quand un autre écran le recouvre, quand le site prend l'écran,
        // en arrière-plan et après la mort du processus. Un écran dépilé perd le sien.
        val states = rememberSaveableStateHolder()
        val bar = remember { BarState() }.also { it.density = LocalDensity.current.density }
        val path = router.path
        val top = path.lastOrNull()
        val keys = path.mapIndexed { i, s -> "$i ${s.encode()}" }
        val known = remember { mutableSetOf<String>() }
        SideEffect { known.addAll(keys) }
        // Une fois sa sortie animée finie, l'écran dépilé rend son état : rouvert plus tard, il repart de zéro.
        LaunchedEffect(keys) { delay(600); (known - keys.toSet()).forEach { states.removeState(it) }; known.retainAll(keys.toSet()) }
        if (router.store.phase != ExploreStore.Phase.LOADING) SideEffect { router.ready() }
        // En haut de la liste, la barre est toujours ouverte ; un nouvel écran l'ouvre aussi. Un écran part de son haut, la liste d'où elle est.
        val atTop by remember { derivedStateOf { list.firstVisibleItemIndex == 0 && list.firstVisibleItemScrollOffset < 80 * bar.density } }
        LaunchedEffect(keys.lastOrNull()) { bar.open(if (top != null || atTop) 0.0 else 1000.0) }
        LaunchedEffect(atTop) { if (atTop && top == null) bar.open(0.0) }
        // Clavier ouvert : la barre s'efface et le grain ne se replie pas, comme sur l'iPhone.
        val typing = WindowInsets.isImeVisible
        bar.held = typing
        val inset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
        val bottom = inset + T.tabbarH + 28.dp // ce que la barre flottante recouvre en bas d'un écran

        // Retour prédictif : l'écran du dessus suit le doigt.
        var swipe by remember { mutableFloatStateOf(0f) }
        LaunchedEffect(keys.lastOrNull()) { swipe = 0f }
        PredictiveBackHandler(enabled = top != null && !router.showsWeb) { progress ->
            try {
                progress.collect { swipe = it.progress }
                router.back()
            } catch (e: CancellationException) {
                swipe = 0f
                throw e
            }
        }

        if (router.showsWeb && !router.settling) {
            // Le site est à l'écran : rien de natif, sauf si la webview n'est plus sur le site (page hors ligne embarquée, sans grain).
            // Fond transparent, pas de capture des touchers : le bouton « Réessayer » de la page reste utilisable.
            if (router.webLost) Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }) {
                ActButton("Revenir à Explorer", Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(T.s4).fillMaxWidth().testTag("wc-web-lost"), main = true) { router.backToExplore() }
            }
            return@WcTheme
        }
        // Opaque et sourde aux touchers : rien n'atteint la webview gardée dessous.
        Box(Modifier.fillMaxSize().background(T.crema).pointerInput(Unit) {}.semantics { testTagsAsResourceId = true }) {
            // Sous le voile d'attente, rien n'est atteignable par TalkBack.
            Box(if (router.settling) Modifier.fillMaxSize().clearAndSetSemantics {} else Modifier.fillMaxSize()) {
                states.SaveableStateProvider("explorer") {
                    ExploreScreen(router, list, bar, if (typing) 0.dp else bottom, if (top != null) Modifier.clearAndSetSemantics {} else Modifier)
                }
                // Un seul écran de la pile est composé, celui du dessus ; les autres attendent, leur état gardé.
                AnimatedContent(
                    targetState = if (top == null) null else keys.last() to top,
                    transitionSpec = {
                        val deeper = (targetState?.first?.substringBefore(' ')?.toIntOrNull() ?: -1) > (initialState?.first?.substringBefore(' ')?.toIntOrNull() ?: -1)
                        if (deeper) slideInHorizontally(tween(260)) { it } togetherWith slideOutHorizontally(tween(260)) { -it / 4 }
                        else slideInHorizontally(tween(220)) { -it / 4 } togetherWith slideOutHorizontally(tween(220)) { it }
                    },
                    modifier = Modifier.fillMaxSize(),
                    label = "pile",
                ) { shown ->
                    // Sans écran au-dessus : une boîte vide de la même taille, qui laisse passer les touchers vers Explorer.
                    if (shown == null) Box(Modifier.fillMaxSize()) else states.SaveableStateProvider(shown.first) {
                        val follow = Modifier.graphicsLayer { if (shown.first == keys.lastOrNull()) translationX = swipe * size.width * .3f }
                        when (val screen = shown.second) {
                            is Screen.Fiche -> CafeScreen(screen.route, router, bar, bottom, follow)
                            is Screen.Liste -> FilteredListScreen(screen.list, router, bar, bottom, follow)
                        }
                    }
                }
                Column(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 12.dp).padding(bottom = 12.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(T.s2)) {
                    // Une action qui n'a pas abouti : dite brièvement ici, et déjà annoncée à TalkBack (AppRouter.say).
                    router.notice?.let { Label(it, T.sub, T.crema, FontWeight.Bold, Modifier.clip(CircleShape).background(T.espresso).padding(horizontal = T.s4, vertical = T.s3).clearAndSetSemantics {}.testTag("wc-avis"), TextAlign.Center) }
                    if (!typing) NativeTabBar(bar, Modifier, router::select)
                }
            }
            if (router.settling) Box(Modifier.fillMaxSize().background(T.crema).pointerInput(Unit) {}, contentAlignment = Alignment.Center) {
                CircularProgressIndicator(Modifier.semantics { contentDescription = "Chargement" }, color = T.cobalt)
            }
        }
    }
}

/** Barre basse native, aux couleurs du grain du site : une pilule flottante, le tampon au centre, en Miel. Repliée : un grain rond Cobalt. */
@Composable
private fun NativeTabBar(bar: BarState, modifier: Modifier, select: (AppRouter.Tab) -> Unit) {
    val haptic = LocalHapticFeedback.current
    val density = LocalDensity.current
    // Comme une barre du système : les libellés grandissent peu, sinon ils ne tiennent plus ; TalkBack lit le nom entier.
    val labelSize = with(density) { (12f * fontScale.coerceAtMost(1.15f)).dp.toSp() }
    BoxWithConstraints(modifier.fillMaxWidth().height(T.tabbarH + 8.dp).testTag("wc-native-bar"), contentAlignment = Alignment.BottomCenter) {
        val open = minOf(maxWidth, 416.dp)
        val width by animateDpAsState(if (bar.collapsed) T.tabbarH else open, tween(240), label = "barre")
        val items by animateFloatAsState(if (bar.collapsed) 0f else 1f, tween(160), label = "onglets")
        Box(
            Modifier.width(width).height(T.tabbarH).clip(CircleShape).background(if (bar.collapsed) T.cobalt else T.paperHi).border(1.5.dp, T.cobalt, CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (bar.collapsed) Box(
                Modifier.fillMaxSize().clickable(onClickLabel = "Ouvrir la navigation", role = Role.Button) { bar.open() }.semantics { contentDescription = "Explorer. Ouvrir la navigation" },
                contentAlignment = Alignment.Center,
            ) { Icon(Icons.bean, null, Modifier.size(26.dp).graphicsLayer { alpha = 1f - items }, T.crema) }
            else Row(Modifier.requiredWidth(open).fillMaxHeight().padding(5.dp).graphicsLayer { alpha = items }.semantics { contentDescription = "Navigation principale" }, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                listOf(AppRouter.Tab.EXPLORE to Icons.navExplore, AppRouter.Tab.MAP to Icons.navMap, null, AppRouter.Tab.PASSPORT to Icons.navPassport, AppRouter.Tab.ME to Icons.navProfile).forEach { slot ->
                    if (slot == null) Spacer(Modifier.width(56.dp)) // la case du tampon
                    else {
                        val (tab, icon) = slot
                        val on = tab == AppRouter.Tab.EXPLORE
                        Column(
                            Modifier.weight(1f).fillMaxHeight().clip(CircleShape).background(if (on) T.cobalt else T.paperHi)
                                .selectable(selected = on, role = Role.Tab) { haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove); select(tab) },
                            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
                        ) {
                            Icon(icon, null, Modifier.size(22.dp), if (on) T.crema else T.cobalt)
                            Text(tab.label, color = if (on) T.crema else T.cobalt, fontSize = labelSize, lineHeight = labelSize * 1.25f, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Clip, softWrap = false)
                        }
                    }
                }
            }
        }
        // Tampon central : une action, pas un onglet. Disque Miel posé sur la case du milieu, un peu plus haut que la barre ; il part avec elle.
        AnimatedVisibility(!bar.collapsed, Modifier.align(Alignment.TopCenter), enter = fadeIn(tween(160)), exit = fadeOut(tween(120))) {
            Box(
                Modifier.size(56.dp).clip(CircleShape).background(T.miel).border(1.5.dp, T.cobalt, CircleShape)
                    .clickable(role = Role.Button) { haptic.performHapticFeedback(HapticFeedbackType.LongPress); select(AppRouter.Tab.STAMP) },
                contentAlignment = Alignment.Center,
            ) { Icon(Icons.navCheckin, "Enregistrer un passage", Modifier.size(28.dp), T.cobalt) }
        }
    }
}
