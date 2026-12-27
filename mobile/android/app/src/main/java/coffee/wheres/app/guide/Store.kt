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
import java.time.Duration
import java.time.Instant
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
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
    }.getOrNull()

    /** Le corps d'une réponse 200, sinon null : tout autre statut veut dire panne. */
    suspend fun text(url: String): String? = withContext(Dispatchers.IO) { fetch(url) { it.inputStream.bufferedReader().use { r -> r.readText() } } }

    /** Télécharge vers un fichier, par un fichier temporaire : jamais de moitié d'image dans le cache. */
    fun download(url: String, to: File): Boolean = fetch(url) { c ->
        val tmp = File(to.parentFile, to.name + ".tmp")
        c.inputStream.use { input -> tmp.outputStream().use { input.copyTo(it) } }
        tmp.renameTo(to)
    } == true
}

/**
 * Repères de temps dans logcat (`adb logcat -s WCPerf`), dans un build debug seulement : un build publié n'écrit rien,
 * et aucun repère ne nomme un café.
 */
object Perf {
    /** Posé par MainActivity quand le build est débogable. */
    var enabled = false
    private val seen = HashSet<String>()
    fun mark(name: String) { if (enabled) Log.i("WCPerf", "$name +${SystemClock.uptimeMillis()}") }
    fun once(name: String) { if (seen.add(name)) mark(name) }
}

class ExploreStore(private val context: Context) {
    enum class Phase { LOADING, READY, FAILED }

    var cafes by mutableStateOf<List<Cafe>>(emptyList())
        private set
    var phase by mutableStateOf(Phase.LOADING)
        private set
    /** La liste affichée a plus de 5 minutes et le site ne l'a pas confirmée : date de cette liste (UNKNOWN si on ne la connaît pas). */
    var staleSince by mutableStateOf<Instant?>(null)
        private set
    /** Une lecture du site est en cours : le bandeau « Hors ligne » attend son verdict. */
    var refreshing by mutableStateOf(false)
        private set
    /** Position connue (lat, lon), seulement si elle est déjà accordée. */
    var here by mutableStateOf<Pair<Double, Double>?>(null)
        private set

    private val details = HashMap<CafeRoute, CafeDetail>()
    private val file = File(context.cacheDir, "explore-${Api.CITY}.json")
    private val prefs = context.getSharedPreferences("wc.explore", Context.MODE_PRIVATE)
    private val first = CompletableDeferred<Unit>()

    /** Dernière liste reçue du site. */
    private var lastSuccess: Instant?
        get() = prefs.getLong("ok", 0).takeIf { it > 0 }?.let(Instant::ofEpochMilli)
        set(value) { prefs.edit().putLong("ok", value?.toEpochMilli() ?: 0).apply() }
    private val isFresh get() = lastSuccess?.let { Duration.between(it, Instant.now()).seconds < 300 } ?: false

    init {
        // La dernière liste connue, lue avant la première image : pas d'écran vide au lancement, et une liste hors ligne.
        // Lecture synchrone assumée : un fichier d'une cinquantaine de Ko, lu et décodé pendant que le splash est encore à l'écran.
        runCatching { file.readText() }.getOrNull()?.let { Cafe.parseList(it) }?.takeIf { it.isNotEmpty() }?.let {
            cafes = it
            phase = Phase.READY
            if (!isFresh) staleSince = lastSuccess ?: UNKNOWN // plus de 5 minutes : à confirmer par le site
            first.complete(Unit)
        }
    }

    fun cafe(route: CafeRoute) = cafes.firstOrNull { it.slug == route.slug && it.citySlug == route.city }

    /** À l'affichage d'Explorer et au retour au premier plan : relire le site seulement si la liste a plus de 5 minutes. */
    suspend fun refreshIfOld() { if (!isFresh || cafes.isEmpty()) refresh() }

    suspend fun refresh() {
        if (refreshing) return
        refreshing = true
        try {
            val json = Api.text(Api.LIST)
            // Une liste vide en 200 est une panne : on garde ce qu'on a, à l'écran comme sur le disque.
            val list = json?.let { withContext(Dispatchers.Default) { Cafe.parseList(it) } }?.takeIf { it.isNotEmpty() }
            if (json != null && list != null) {
                cafes = list
                lastSuccess = Instant.now()
                staleSince = null
                phase = Phase.READY
                withContext(Dispatchers.IO) { runCatching { File(file.path + ".tmp").apply { writeText(json) }.renameTo(file) } }
            } else if (cafes.isEmpty()) {
                phase = Phase.FAILED
            } else {
                staleSince = lastSuccess ?: UNKNOWN
            }
            first.complete(Unit)
            here = withContext(Dispatchers.IO) { lastPosition() }
        } finally {
            refreshing = false
        }
    }

    /** La première réponse, liste ou échec : un lien vers une fiche reçu au lancement attend de savoir si son café est dans le guide. */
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

    companion object {
        /** Une liste gardée dont on ne connaît pas la date : le bandeau le dit sans date. */
        val UNKNOWN: Instant = Instant.EPOCH
    }
}

/**
 * Photos du site : décodées à la taille affichée, gardées en mémoire (retour sur la liste sans clignotement) et sur disque (hors ligne).
 * Maison, sans bibliothèque : une image par adresse, des adresses versionnées par le site (`?v=`), donc jamais d'invalidation.
 */
@OptIn(ExperimentalCoroutinesApi::class)
object Images {
    private val memory = object : LruCache<String, Bitmap>((Runtime.getRuntime().maxMemory() / 8 / 1024).toInt()) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount / 1024
    }
    private const val DISK_MAX = 60L * 1024 * 1024
    /** Au plus quatre téléchargements à la fois : une liste qui défile ne sature pas le réseau. */
    private val network = Dispatchers.IO.limitedParallelism(4)
    private val scope = CoroutineScope(SupervisorJob() + network)
    /** Un seul téléchargement par adresse : deux tailles de la même photo attendent le même fichier. */
    private val downloads = ConcurrentHashMap<String, Deferred<Boolean>>()

    private fun key(url: String, px: Int) = "$px $url"
    fun cached(url: String, px: Int): Bitmap? = memory.get(key(url, px))

    /** `px` : le plus grand côté affiché, en pixels. null : pas d'image (réseau, format). */
    suspend fun load(context: Context, url: String, px: Int): Bitmap? = cached(url, px) ?: runCatching {
        val dir = File(context.cacheDir, "images")
        val file = File(dir, MessageDigest.getInstance("SHA-256").digest(url.toByteArray()).joinToString("") { "%02x".format(it) })
        val here = withContext(Dispatchers.IO) { dir.mkdirs(); file.exists() }
        if (!here) {
            val job = downloads.getOrPut(url) { scope.async { Api.download(url, file) } }
            try { if (!job.await()) return@runCatching null } finally { downloads.remove(url, job) }
        }
        withContext(Dispatchers.IO) {
            file.setLastModified(System.currentTimeMillis())
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= px) sample *= 2
            val bitmap = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
            if (bitmap == null) file.delete() else memory.put(key(url, px), bitmap)
            bitmap
        }
    }.getOrNull()

    /** Au lancement, hors du fil principal : les fichiers les plus anciens partent au-delà de 60 Mo. */
    suspend fun trim(context: Context) = withContext(Dispatchers.IO) {
        runCatching {
            val files = File(context.cacheDir, "images").listFiles()?.sortedByDescending { it.lastModified() } ?: return@runCatching
            var total = 0L
            for (f in files) { total += f.length(); if (total > DISK_MAX) f.delete() }
        }
    }
}
