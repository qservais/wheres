package coffee.wheres.app.guide

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.location.LocationManager
import android.os.SystemClock
import android.util.Log
import android.util.LruCache
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.time.Instant
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Le contrat public (docs/api-mobile.md) : ni session, ni cookie, ni donnée de membre. */
object Api {
    const val CITY = "liege" // shortcut: une seule ville dans le guide ; un choix de ville le jour où une deuxième ouvre.
    const val LIST = "${Site.BASE}/api/cafes.json?city=$CITY"
    fun detail(route: CafeRoute) = "${Site.BASE}/api/cafes/${route.city}/${route.slug}.json"

    private fun <T> fetch(url: String, read: (HttpURLConnection) -> T): T? = runCatching {
        val c = URL(url).openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 10_000
            c.readTimeout = 10_000
            c.instanceFollowRedirects = false // le contrat répond 200 ou c'est une panne
            if (c.responseCode == 200) read(c) else null
        } finally {
            c.disconnect()
        }
    }.onFailure { Log.w("WCNet", "échec réseau : ${it.javaClass.simpleName}") }.getOrNull() // le type de panne, jamais l'adresse ni le contenu

    /** Le corps d'une réponse 200, sinon null : tout autre statut veut dire panne. */
    suspend fun text(url: String): String? = withContext(Dispatchers.IO) { fetch(url) { it.inputStream.bufferedReader().use { r -> r.readText() } } }

    /** Télécharge vers un fichier, par un fichier temporaire : jamais de moitié d'image dans le cache. */
    fun download(url: String, to: File): Boolean = fetch(url) { c ->
        val tmp = File(to.parentFile, to.name + ".tmp")
        c.inputStream.use { input -> tmp.outputStream().use { input.copyTo(it) } }
        tmp.renameTo(to)
    } == true
}

/** Repères de temps dans logcat (`adb logcat -s WCPerf`) : des noms d'écran, jamais de contenu de membre. */
object Perf {
    private val seen = HashSet<String>()
    fun mark(name: String) { Log.i("WCPerf", "$name +${SystemClock.uptimeMillis()}") }
    fun once(name: String) { if (seen.add(name)) mark(name) }
}

class ExploreStore(private val context: Context) {
    enum class Phase { LOADING, READY, FAILED }

    var cafes by mutableStateOf<List<Cafe>>(emptyList())
        private set
    var phase by mutableStateOf(Phase.LOADING)
        private set
    /** La liste affichée vient du disque et le site ne répond pas : date de cette liste. */
    var staleSince by mutableStateOf<Instant?>(null)
        private set
    /** Position connue (lat, lon), seulement si elle est déjà accordée. */
    var here by mutableStateOf<Pair<Double, Double>?>(null)
        private set

    private val details = HashMap<CafeRoute, CafeDetail>()
    private val file = File(context.cacheDir, "explore-${Api.CITY}.json")
    private val first = CompletableDeferred<Unit>()

    init {
        // La dernière liste connue, lue avant la première image : pas d'écran vide au lancement, et une liste hors ligne.
        runCatching { file.readText() }.getOrNull()?.let { Cafe.parseList(it) }?.let {
            cafes = it
            phase = Phase.READY
            first.complete(Unit)
        }
    }

    fun cafe(route: CafeRoute) = cafes.firstOrNull { it.slug == route.slug && it.citySlug == route.city }

    suspend fun refresh() {
        val json = Api.text(Api.LIST)
        val list = json?.let { withContext(Dispatchers.Default) { Cafe.parseList(it) } }
        if (json != null && list != null) {
            cafes = list
            staleSince = null
            phase = Phase.READY
            withContext(Dispatchers.IO) { runCatching { File(file.path + ".tmp").apply { writeText(json) }.renameTo(file) } }
        } else if (cafes.isEmpty()) {
            phase = Phase.FAILED
        } else {
            staleSince = Instant.ofEpochMilli(file.lastModified())
        }
        first.complete(Unit)
        here = lastPosition()
    }

    /** La première réponse, liste ou échec : un lien reçu au lancement attend de savoir si son café est dans le guide. */
    suspend fun settled() = first.await()

    /**
     * La position, seulement si elle est déjà accordée : Explorer ne pose jamais la question et n'ajoute aucune permission.
     * shortcut: dernière position connue du système, de moins de 15 minutes ; une mesure fraîche le jour où Explorer trie par distance.
     */
    @SuppressLint("MissingPermission") // vérifiée juste dessous, à la main
    private fun lastPosition(): Pair<Double, Double>? {
        val granted = listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION).any { context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
        if (!granted) return null
        val manager = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return null
        return runCatching {
            manager.getProviders(true).mapNotNull { manager.getLastKnownLocation(it) }
                .filter { SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos < 15 * 60 * 1_000_000_000L }
                .maxByOrNull { it.elapsedRealtimeNanos }?.let { it.latitude to it.longitude }
        }.getOrNull()
    }

    fun distance(cafe: Cafe): String? = here?.let { (lat, lon) -> Distance.meters(lat, lon, cafe.lat, cafe.lon) }?.takeIf { it <= Distance.REACH }?.let(Distance::label)

    /**
     * Le détail d'une fiche, frais. null : la route ne répond pas 200 ou ne rend pas notre JSON (le site en panne rend une page HTML) ;
     * la fiche garde alors ce que la liste sait.
     */
    suspend fun detail(route: CafeRoute): CafeDetail? {
        val d = Api.text(Api.detail(route))?.let { CafeDetail.parse(it) }?.takeIf { it.slug == route.slug } ?: return null
        details[route] = d
        return d
    }

    fun knownDetail(route: CafeRoute) = details[route]
}

/**
 * Photos du site : décodées à la taille affichée, gardées en mémoire (retour sur la liste sans clignotement) et sur disque (hors ligne).
 * Maison, sans bibliothèque : une image par adresse, des adresses versionnées par le site (`?v=`), donc jamais d'invalidation.
 */
object Images {
    private val memory = object : LruCache<String, Bitmap>((Runtime.getRuntime().maxMemory() / 8 / 1024).toInt()) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount / 1024
    }
    private const val DISK_MAX = 60L * 1024 * 1024

    private fun key(url: String, px: Int) = "$px $url"
    fun cached(url: String, px: Int): Bitmap? = memory.get(key(url, px))

    /** `px` : le plus grand côté affiché, en pixels. null : pas d'image (réseau, format). */
    suspend fun load(context: Context, url: String, px: Int): Bitmap? = cached(url, px) ?: withContext(Dispatchers.IO) {
        runCatching {
            val dir = File(context.cacheDir, "images").apply { mkdirs() }
            val name = MessageDigest.getInstance("SHA-256").digest(url.toByteArray()).joinToString("") { "%02x".format(it) }
            val file = File(dir, name)
            if (!file.exists() && !Api.download(url, file)) return@runCatching null
            file.setLastModified(System.currentTimeMillis())
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= px) sample *= 2
            val bitmap = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
            if (bitmap == null) file.delete() else memory.put(key(url, px), bitmap)
            bitmap
        }.getOrNull()
    }

    /** Au lancement, hors du fil principal : les fichiers les plus anciens partent au-delà de 60 Mo. */
    suspend fun trim(context: Context) = withContext(Dispatchers.IO) {
        runCatching {
            val files = File(context.cacheDir, "images").listFiles()?.sortedByDescending { it.lastModified() } ?: return@runCatching
            var total = 0L
            for (f in files) { total += f.length(); if (total > DISK_MAX) f.delete() }
        }
    }
}
