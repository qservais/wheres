package coffee.wheres.app.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.unit.dp

/**
 * Les pictos du site, tracé pour tracé : public/brand/icons/sprite.svg (ids wc-*), la planche que lit src/components/Icon.astro.
 * Grille 24, trait 1,8 (2,25 pour la barre), une seule couleur donnée par `tint`. Un picto redessiné dans la planche se recopie ici.
 */
object Icons {
    private class Draw(val b: ImageVector.Builder, val width: Float) {
        private val ink = SolidColor(Color.Black)
        fun line(d: String) { b.addPath(addPathNodes(d), stroke = ink, strokeLineWidth = width, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round) }
        fun fill(d: String, evenOdd: Boolean = false) { b.addPath(addPathNodes(d), fill = ink, pathFillType = if (evenOdd) PathFillType.EvenOdd else PathFillType.NonZero) }
        private fun ring(cx: Float, cy: Float, rx: Float, ry: Float) = "M${cx - rx} ${cy}a$rx $ry 0 1 0 ${2 * rx} 0a$rx $ry 0 1 0 ${-2 * rx} 0z"
        fun circle(cx: Float, cy: Float, r: Float) = line(ring(cx, cy, r, r))
        fun dot(cx: Float, cy: Float, r: Float) = fill(ring(cx, cy, r, r))
        fun ellipse(cx: Float, cy: Float, rx: Float, ry: Float) = line(ring(cx, cy, rx, ry))
    }

    private fun icon(width: Float = 1.8f, draw: Draw.() -> Unit): ImageVector =
        ImageVector.Builder(defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f).also { Draw(it, width).draw() }.build()

    // Barre : icônes maison, trait 2,25.
    val navExplore by lazy {
        icon(2.25f) {
            circle(12f, 12f, 9.4f)
            line("M12 5.2v1.4M12 17.4v1.4M5.2 12h1.4M17.4 12h1.4")
            b.addGroup(rotate = 40f, pivotX = 12f, pivotY = 12f)
            fill("M12 7.6a2.6 4.4 0 1 0 0 8.8a2.6 4.4 0 1 0 0-8.8zM12.7 8.6C10.6 10.6 13.6 13.4 11.3 15.4C12.6 13.2 9.9 10.8 12.7 8.6z", evenOdd = true)
            b.clearGroup()
        }
    }
    val navMap by lazy {
        icon(2.25f) {
            line("M2.8 9.6 8.6 7.8l6.8 1.8 5.8-1.8v11l-5.8 1.8-6.8-1.8-5.8 1.8z")
            line("M8.6 7.8v11M15.4 9.6v11")
            line("M12 6.6v6.2")
            dot(12f, 4.4f, 2.4f); circle(12f, 4.4f, 2.4f)
        }
    }
    val navPassport by lazy {
        icon(2.25f) {
            line("M14.8 21.2H6.2a1.4 1.4 0 0 1-1.4-1.4V4.2a1.4 1.4 0 0 1 1.4-1.4h10.6a1.4 1.4 0 0 1 1.4 1.4v6.2M8.4 3v18")
            circle(17.2f, 16.6f, 4.4f)
            dot(17.2f, 16.6f, 1.1f)
        }
    }
    val navProfile by lazy {
        icon(2.25f) {
            line("M3.2 16.4C2.8 10.6 6 6.6 10.4 6.6c4 0 6.8 2.8 7.3 6.6")
            line("M17.7 13.2c2.2.4 3.8 1.2 4.1 2.2.2.8-.6 1-2 1H3.2")
            line("M10.4 6.6c-1.6 2.4-2.2 5.8-2 9.8")
            dot(10.4f, 5.2f, 1.1f)
        }
    }
    val navCheckin by lazy {
        icon(2.25f) {
            circle(12f, 5.2f, 2.6f)
            line("M10.6 7.6 10 11.6h4l-.6-4M4.6 13.4a1.8 1.8 0 0 1 1.8-1.8h11.2a1.8 1.8 0 0 1 1.8 1.8v2.4H4.6zM5 20.4h3.2M10.4 20.4h3.2M15.8 20.4H19")
        }
    }

    val bean by lazy { icon { line("M17.9 3.4c3.5 2.7 3.3 8.1-.1 12.7s-8.3 6.7-11.7 4.1-3.3-8.1.1-12.7 8.3-6.7 11.7-4.1ZM16.3 4.2c-5.8 3.8-2.9 10.5-8.6 15.9") } }
    val route by lazy { icon { circle(5.5f, 18.3f, 2.4f); circle(18.5f, 5.7f, 2.4f); line("M8 18.3h8a3.7 3.7 0 0 0 0-7.4H8a2.7 2.7 0 0 1 0-5.4h8") } }
    val stamp by lazy { icon { line("M9 12c.5-1.8.8-2.9.2-4.1a4 4 0 1 1 5.6 0c-.5 1.2-.3 2.3.2 4.1l4 2.4v3.3H5v-3.3zM4 21h16") } }
    val pin by lazy { icon { line("M12 22S4.2 14.5 4.2 10A7.8 7.8 0 0 1 19.8 10C19.8 14.5 12 22 12 22Z"); circle(12f, 10f, 2.7f) } }
    val chevronDown by lazy { icon { line("m5 9 7 7 7-7") } }
    val chevronRight by lazy { icon { line("m9 5 7 7-7 7") } }
    val arrowLeft by lazy { icon { line("M20 12H4m6-6-6 6 6 6") } }
    val arrowUpRight by lazy { icon { line("M5 19 19 5M8 5h11v11") } }
    val website by lazy { icon { circle(12f, 12f, 9f); ellipse(12f, 12f, 4f, 9f); line("M3.8 8h16.4m-16.4 8h16.4") } }
    val instagram by lazy {
        icon {
            line("M8.2 3h7.6a5.2 5.2 0 0 1 5.2 5.2v7.6a5.2 5.2 0 0 1-5.2 5.2H8.2a5.2 5.2 0 0 1-5.2-5.2V8.2A5.2 5.2 0 0 1 8.2 3z")
            circle(12f, 12f, 4.2f)
            dot(17.2f, 6.8f, 1.2f)
        }
    }
    val facebook by lazy {
        icon {
            b.addGroup(scaleX = .85f, scaleY = .85f, translationX = 1.8f, translationY = 1.8f)
            fill("M24 12.073c0-6.627-5.373-12-12-12s-12 5.373-12 12c0 5.99 4.388 10.954 10.125 11.854v-8.385H7.078v-3.47h3.047V9.43c0-3.007 1.792-4.669 4.533-4.669 1.312 0 2.686.235 2.686.235v2.953H15.83c-1.491 0-1.956.925-1.956 1.874v2.25h3.328l-.532 3.47h-2.796v8.385C19.612 23.027 24 18.062 24 12.073z")
            b.clearGroup()
        }
    }
    val phone by lazy { icon { line("M6 3 3 6c.6 7.9 6.1 13.4 14 15l4-4-5-3-2.2 2c-3.1-1.7-4.5-3-5.9-6L10 8z") } }
    val share by lazy { icon { circle(18f, 4f, 2.5f); circle(5f, 12f, 2.5f); circle(18f, 20f, 2.5f); line("m7.1 10.7 8.6-5.3m-8.6 7.9 8.6 5.3") } }
    val heart by lazy { icon { line("M12 20.5 4.3 13A5.2 5.2 0 0 1 12 6.1 5.2 5.2 0 0 1 19.7 13z") } }
    val heartFilled by lazy { icon { fill("M12 20.5 4.3 13A5.2 5.2 0 0 1 12 6.1 5.2 5.2 0 0 1 19.7 13z") } }
    val bookmark by lazy { icon { line("M6.5 3.2h11v17.6L12 16l-5.5 4.8z") } }
    val bookmarkFilled by lazy { icon { fill("M6.5 3.2h11v17.6L12 16l-5.5 4.8z") } }
    val search by lazy { icon { circle(10.3f, 10.3f, 6.3f); line("M15 15 20.7 20.7") } }
    val check by lazy { icon { line("m4.5 12 5 5L20 6.5") } }
    val close by lazy { icon { line("m5 5 14 14M19 5 5 19") } }
    val alert by lazy { icon { line("M12 3 22 20H2zM12 9v5"); dot(12f, 17f, 1.1f) } }
    val coffee by lazy { icon { line("M4 9h12v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5zM16 10h2.5a2.5 2.5 0 0 1 0 5H16M3 22h15M8 6c-2-2 2-3 0-5M13 6c-2-2 2-3 0-5") } }
}
