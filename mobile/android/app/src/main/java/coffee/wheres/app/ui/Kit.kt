package coffee.wheres.app.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coffee.wheres.app.R
import coffee.wheres.app.guide.Images
import coffee.wheres.app.guide.OpenStatus
import java.util.Locale

// Les valeurs de DesignTokens (fichier généré depuis design/tokens.json) prêtes pour Compose, et les pièces du kit d'interface
// (docs/DESIGN-SYSTEM.md) : pilules, pastilles, ligne d'ouverture, photo distante. Rien ne se décide ici : une valeur se change dans le JSON.
// Seuls les commandes et les sélecteurs s'arrondissent ; photos et panneaux gardent leurs bords nets.
object T {
    val crema = Color(DesignTokens.crema)
    val cobalt = Color(DesignTokens.cobalt)
    val miel = Color(DesignTokens.miel)
    val tomate = Color(DesignTokens.tomate)
    val espresso = Color(DesignTokens.espresso)
    val paperHi = Color(DesignTokens.paperHi)
    val muted = Color(DesignTokens.muted)
    // Deux rôles de tokens.css que design/tokens.json ne porte pas encore (comme sur iOS) : à y reprendre quand il les aura.
    /** --paper-lo : papier foncé (93 % Crema, 7 % Espresso). */
    val paperLo = Color(0xFFE6DECC)
    /** --hairline : filet de séparation. */
    val hairline = cobalt.copy(alpha = 0.23f)

    val actionH = DesignTokens.actionH.dp
    val rowH = DesignTokens.rowH.dp
    val tabbarH = DesignTokens.tabbarH.dp
    val icon = DesignTokens.iconRow.dp
    /** Cible tactile : 48 dp sur Android (le jeton `tap`, 44, est la mesure du web et d'iOS). */
    val tap = 48.dp
    val s2 = DesignTokens.s2.dp
    val s3 = DesignTokens.s3.dp
    val s4 = DesignTokens.s4.dp
    val s5 = DesignTokens.s5.dp

    // Tailles en sp : elles suivent la taille de police du système, jusqu'à 200 %.
    val caption = DesignTokens.fs2xs.sp
    val foot = DesignTokens.fsXs.sp
    val sub = DesignTokens.fsSm.sp
    val body = DesignTokens.fsMd.sp

    /** Bowlby One (SIL OFL 1.1, public/fonts/LICENSES.md), le fichier que l'app iOS embarque déjà. */
    val display = FontFamily(Font(R.font.bowlby_one))
}

/** Material 3 aux couleurs de la marque : jamais le thème dynamique du système, pas de thème sombre (le site n'en a pas). */
@Composable
fun WcTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = lightColorScheme(
            primary = T.cobalt, onPrimary = T.crema, secondary = T.miel, onSecondary = T.cobalt, tertiary = T.tomate, onTertiary = T.crema,
            background = T.crema, onBackground = T.cobalt, surface = T.crema, onSurface = T.cobalt, surfaceVariant = T.paperHi, onSurfaceVariant = T.muted,
            error = T.tomate, onError = T.crema, outline = T.cobalt, outlineVariant = T.hairline,
            // Aucune teinte par défaut de Material ne doit passer : l'indicateur de rafraîchissement lit surfaceContainerHigh.
            surfaceContainerLowest = T.paperHi, surfaceContainerLow = T.paperHi, surfaceContainer = T.paperHi, surfaceContainerHigh = T.paperHi,
            surfaceContainerHighest = T.paperHi, surfaceTint = T.cobalt, primaryContainer = T.paperHi, onPrimaryContainer = T.cobalt,
            secondaryContainer = T.miel, onSecondaryContainer = T.cobalt, inverseSurface = T.cobalt, inverseOnSurface = T.crema, scrim = T.espresso,
        ),
    ) {
        // Les ondulations au toucher prennent la couleur du contenu : Cobalt, pas le noir par défaut.
        CompositionLocalProvider(LocalContentColor provides T.cobalt, content = content)
    }
}

/** Vrai quand le texte est très agrandi : les lignes à deux colonnes s'empilent. */
@Composable
fun bigText() = LocalDensity.current.fontScale >= 1.5f

@Composable
fun Label(text: String, size: TextUnit = T.body, color: Color = T.cobalt, weight: FontWeight = FontWeight.Normal, modifier: Modifier = Modifier, align: TextAlign? = null) =
    Text(text, modifier, color = color, fontSize = size, fontWeight = weight, textAlign = align, lineHeight = size * 1.35f)

/** `.act` et `.act act-main` : une pilule de 54 dp, contour Cobalt ou aplat Miel. */
@Composable
fun ActButton(text: String, modifier: Modifier = Modifier, icon: ImageVector? = null, main: Boolean = false, hint: String? = null, onClick: () -> Unit) {
    Row(
        modifier.heightIn(min = T.actionH).clip(CircleShape).background(if (main) T.miel else T.paperHi)
            .then(if (main) Modifier else Modifier.border(1.5.dp, T.cobalt, CircleShape))
            .clickable(onClickLabel = hint, role = Role.Button, onClick = onClick).padding(horizontal = 20.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(T.s2, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) Icon(icon, null, Modifier.size(T.icon), T.cobalt)
        Label(text, weight = FontWeight.Bold, align = TextAlign.Center)
    }
}

/** Pastille de filtre : ronde, 48 dp, rien de coché au départ. L'état se lit au remplissage, à la coche et dans TalkBack, pas à la couleur seule. */
@Composable
fun FilterChip(label: String, on: Boolean, toggle: () -> Unit) {
    Row(
        Modifier.heightIn(min = T.tap).clip(CircleShape).background(if (on) T.cobalt else T.paperHi).border(1.5.dp, if (on) T.cobalt else T.hairline, CircleShape)
            .toggleable(value = on, role = Role.Checkbox, onValueChange = { toggle() }).padding(horizontal = T.s4),
        horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        if (on) Icon(Icons.check, null, Modifier.size(16.dp), T.crema)
        Label(label, T.sub, if (on) T.crema else T.cobalt, FontWeight.SemiBold)
    }
}

/** `AttrChip` : pastille à contour fin. Avec `onClick`, elle mène quelque part : 48 dp de haut pour le doigt. */
@Composable
fun AttrChip(label: String, hint: String? = null, onClick: (() -> Unit)? = null) {
    val shape = Modifier.clip(CircleShape).background(T.paperHi).border(1.5.dp, T.hairline, CircleShape)
    if (onClick == null) Label(label, T.sub, weight = FontWeight.SemiBold, modifier = shape.padding(horizontal = 14.dp, vertical = 8.dp))
    else Box(shape.heightIn(min = T.tap).clickable(onClickLabel = hint, role = Role.Button, onClick = onClick).padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
        Label(label, T.sub, weight = FontWeight.SemiBold)
    }
}

/** « Ouvert jusqu’à 18 h », « Fermé Rouvre demain à 8 h 30 », « Horaires à confirmer » : le texte dit l'état, le point l'accompagne. */
@Composable
fun OpenLine(status: OpenStatus, modifier: Modifier = Modifier, size: TextUnit = T.sub) {
    Row(modifier.clearAndSetSemantics { contentDescription = status.spoken }, horizontalArrangement = Arrangement.spacedBy(T.s2), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).background(if (status.isShut) T.tomate else T.cobalt, CircleShape))
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(status.lead) }
                status.rest?.let { append("  $it") }
            },
            color = T.cobalt, fontSize = size, lineHeight = size * 1.35f,
        )
    }
}

@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier, align: TextAlign? = null) =
    Text(text.uppercase(Locale.FRENCH), modifier.semantics { heading() }, color = T.cobalt, fontSize = 20.sp, fontFamily = T.display, textAlign = align, lineHeight = 26.sp)

@Composable
fun Hairline(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(1.dp).background(T.hairline))

/** Photo du site : décodée à la taille affichée, gardée en mémoire et sur disque (Images). Décorative : le nom du café est à côté. */
@Composable
fun RemoteImage(url: String?, px: Int, modifier: Modifier = Modifier, scale: ContentScale = ContentScale.Crop, placeholder: Boolean = true) {
    val context = LocalContext.current.applicationContext
    var bitmap by remember(url, px) { mutableStateOf(url?.let { Images.cached(it, px) }) }
    var missing by remember(url) { mutableStateOf(false) }
    LaunchedEffect(url, px) {
        if (bitmap != null || url == null) return@LaunchedEffect
        val loaded = Images.load(context, url, px)
        if (loaded == null) missing = true else bitmap = loaded
    }
    Box(if (placeholder) modifier.background(T.paperLo) else modifier, contentAlignment = Alignment.Center) {
        val image = remember(bitmap) { bitmap?.asImageBitmap() }
        if (image != null) Image(image, null, Modifier.fillMaxSize(), contentScale = scale)
        else if (placeholder && (missing || url == null)) Icon(Icons.coffee, null, Modifier.size(28.dp), T.muted)
    }
}

/** `Seg` du site : les vues d'un même écran. Piste papier foncé, segment actif en pilule Cobalt, 48 dp. */
@Composable
fun <K> Seg(label: String, items: List<Pair<K, String>>, on: K, modifier: Modifier = Modifier, pick: (K) -> Unit) {
    Row(modifier.fillMaxWidth().clip(CircleShape).background(T.paperLo).selectableGroup().semantics { contentDescription = label }) {
        items.forEach { (id, text) ->
            val active = id == on
            Box(
                Modifier.weight(1f).heightIn(min = T.tap).clip(CircleShape).background(if (active) T.cobalt else Color.Transparent)
                    .selectable(selected = active, role = Role.Tab) { pick(id) }.padding(horizontal = 4.dp, vertical = 6.dp),
                contentAlignment = Alignment.Center,
            ) { Label(text, T.sub, if (active) T.crema else T.cobalt, FontWeight.Bold, align = TextAlign.Center) }
        }
    }
}

/** Un titre d'écran compact, en capitales : Explorer, une liste filtrée, le nom d'un café quand sa photo est passée. */
@Composable
fun ScreenTitle(text: String, modifier: Modifier = Modifier, size: TextUnit = 20.sp, align: TextAlign = TextAlign.Center) =
    Text(text.uppercase(Locale.FRENCH), modifier, color = T.cobalt, fontSize = size, fontFamily = T.display, textAlign = align, maxLines = 1, overflow = TextOverflow.Ellipsis)
