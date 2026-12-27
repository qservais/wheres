package coffee.wheres.app

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Bundle
import android.view.ViewGroup
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import coffee.wheres.app.ui.DesignTokens
import coffee.wheres.app.ui.NativeRoot
import com.getcapacitor.BridgeActivity

/**
 * L'activité Capacitor de toujours (webview, plugins, splash, User-Agent de l'app), avec une couche Compose posée par-dessus la webview
 * pour Explorer et la fiche (issue 219). AppRouter montre l'une ou l'autre.
 * Retour arrière : `wc_native_explorer` à faux (res/values/wc_native.xml) rend exactement le démarrage d'avant, dans la webview seule.
 */
class MainActivity : BridgeActivity() {
    private var router: AppRouter? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (bridge == null || !nativeExplorer()) return
        window.decorView.setBackgroundColor(DesignTokens.crema.toInt()) // sous les barres du système : le papier, pas le blanc du thème
        val router = AppRouter(this, savedInstanceState?.getBundle(STATE)).also { this.router = it }
        addContentView(
            ComposeView(this).apply {
                router.layer = this
                id = R.id.wc_native_layer // un identifiant : Compose retrouve la position de la liste après une recréation
                setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed)
                setContent { NativeRoot(router) }
            },
            ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT),
        )
        router.attach()
        // Lancement par un lien : super.onCreate a déjà donné l'intent au pont, avant que le routeur existe. Après une recréation, l'état gardé prime.
        if (savedInstanceState == null) router.open(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        router?.open(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        router?.let { outState.putBundle(STATE, it.save()) }
    }

    /** L'extra `wc_native_explorer` ne vaut que dans un build débogable (tests de fumée) : une autre app ne peut pas changer le mode d'un build publié. */
    private fun nativeExplorer(): Boolean {
        val debuggable = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        return if (debuggable && intent?.hasExtra(FLAG) == true) intent.getBooleanExtra(FLAG, true) else resources.getBoolean(R.bool.wc_native_explorer)
    }

    private companion object {
        const val STATE = "wc.native"
        const val FLAG = "wc_native_explorer"
    }
}
