package com.aljaroudi.muntathir.data.library

import android.content.Context
import android.util.Log
import com.aljaroudi.muntathir.assets.AssetPackBackend
import com.aljaroudi.muntathir.assets.ContentPack
import com.aljaroudi.muntathir.core.hadith.LibraryStatus
import com.aljaroudi.muntathir.core.highlight.QuranUserStore
import com.aljaroudi.muntathir.data.AppScope
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import javax.inject.Inject
import javax.inject.Singleton

/** The app's hadith-schema libraries, each created on first use. */
@Singleton
class ContentLibraries
    @Inject
    constructor(
        @ApplicationContext context: Context,
        backend: AssetPackBackend,
        @AppScope scope: CoroutineScope,
        user: QuranUserStore,
    ) {
        private val hadithLibrary =
            lazy {
                val library = ContentLibrary(context, ContentPack.Hadith, backend, scope)
                scope.launch {
                    combine(library.state, user.highlights, user.bookmarks) { state, highlights, bookmarks ->
                        if (state.status != LibraryStatus.Ready) return@combine null
                        state.revision to (highlights.map { it.source } + bookmarks.map { it.source }).toSet()
                    }.distinctUntilChanged().collect { input ->
                        if (input == null) return@collect
                        try {
                            user.migrateNahj(library.reader)
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (failure: Exception) {
                            Log.e("ContentLibraries", "Could not migrate saved Nahj passages", failure)
                        }
                    }
                }
                library
            }

        /** Fast-follow, like iOS's essential pack: requested once if Play hasn't delivered it. */
        private val supplicationsLibrary =
            lazy { ContentLibrary(context, ContentPack.Supplications, backend, scope, autoDownload = true) }

        val hadith by hadithLibrary
        val supplications by supplicationsLibrary

        fun get(pack: ContentPack): ContentLibrary? =
            when (pack) {
                ContentPack.Hadith -> hadith
                ContentPack.Supplications -> supplications
                else -> null
            }

        /** Started libraries only: a library nobody opened has nothing to resume. */
        private val started
            get() = listOf(hadithLibrary, supplicationsLibrary).filter(Lazy<*>::isInitialized).map { it.value }

        fun onForeground() = started.forEach(ContentLibrary::onForeground)

        fun onBackground() = started.forEach(ContentLibrary::onBackground)
    }
