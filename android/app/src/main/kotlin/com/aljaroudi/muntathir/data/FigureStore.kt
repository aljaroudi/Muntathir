package com.aljaroudi.muntathir.data

import android.content.Context
import android.content.res.AssetManager
import com.aljaroudi.muntathir.BuildConfig
import com.aljaroudi.muntathir.core.calendar.EventLibrary
import com.aljaroudi.muntathir.core.figures.FigureLibrary
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.stateIn
import javax.inject.Inject
import javax.inject.Singleton

sealed interface FigureLoad {
    data object Loading : FigureLoad

    data object Failed : FigureLoad

    data class Loaded(
        val library: FigureLibrary,
    ) : FigureLoad
}

/** The library when it's loaded, else `null`. */
val FigureLoad.library: FigureLibrary? get() = (this as? FigureLoad.Loaded)?.library

/**
 * Swift `FigureStore`: `Figures/figures.json` from the install-time `figures` asset pack, parsed once off the
 * main thread on first use. Install-time packs are merged into the app's assets, so no download is involved.
 */
@Singleton
class FigureStore
    @Inject
    constructor(
        @ApplicationContext context: Context,
        events: EventLibrary,
        @AppScope scope: CoroutineScope,
    ) {
        val state: StateFlow<FigureLoad> =
            flow {
                val loaded =
                    try {
                        val text = read(context.assets)
                        FigureLoad.Loaded(FigureLibrary(text, events.events))
                    } catch (_: Exception) {
                        // Unreadable, malformed or invalid data (Swift `FigureLibrary.Failure`, `DecodingError`).
                        FigureLoad.Failed
                    }
                emit(loaded)
            }.flowOn(Dispatchers.IO)
                .stateIn(scope, SharingStarted.Lazily, FigureLoad.Loading)

        companion object {
            private const val ASSET = "Figures/figures.json"

            /** Debug builds' base copy, for checkouts whose `figures` pack hasn't been staged by `just android-packs`. */
            private const val DEBUG_ASSET = "figures-debug/figures.json"

            fun read(assets: AssetManager): String {
                val stream =
                    try {
                        assets.open(ASSET)
                    } catch (error: java.io.IOException) {
                        if (!BuildConfig.DEBUG) throw error
                        assets.open(DEBUG_ASSET)
                    }
                return stream.use { it.readBytes().decodeToString() }
            }
        }
    }
