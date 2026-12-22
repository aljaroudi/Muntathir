package com.aljaroudi.muntathir.ui.figures

import android.content.res.AssetManager
import android.graphics.BitmapFactory
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import java.io.IOException

private var files: Map<String, String>? = null

@Synchronized
private fun artworkFiles(assets: AssetManager): Map<String, String> {
    files?.let { return it }
    val manifest = assets.open("figure-artwork.json").bufferedReader().use { it.readText() }
    return Json.decodeFromString<Map<String, String>>(manifest).also { files = it }
}

@Composable
internal fun rememberFigureArtwork(
    id: String?,
    thumbnail: Boolean = false,
): ImageBitmap? {
    if (id == null) return null
    val assets = LocalContext.current.assets
    return key(id, thumbnail) {
        produceState<ImageBitmap?>(null) {
            value =
                withContext(Dispatchers.IO) {
                    try {
                        val file = artworkFiles(assets)[id] ?: return@withContext null
                        val options = BitmapFactory.Options().apply { inSampleSize = if (thumbnail) 8 else 1 }
                        assets.open(file).use { BitmapFactory.decodeStream(it, null, options)?.asImageBitmap() }
                    } catch (_: IOException) {
                        null
                    }
                }
        }.value
    }
}
