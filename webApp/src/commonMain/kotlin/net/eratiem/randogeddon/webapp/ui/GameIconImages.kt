package net.eratiem.randogeddon.webapp.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.GameIconRef
import net.eratiem.randogeddon.shared.web.gameIcons
import net.eratiem.randogeddon.webapp.api.Answer
import net.eratiem.randogeddon.webapp.api.call
import net.eratiem.randogeddon.webapp.app.Platform

/**
 * The games' icons for as long as the page is open: which games have one (asked once, by the first chip, and again
 * after a change in the admin panel), and their pictures decoded, the last ones used (an icon is small: 128 pixels).
 * A picture asked for by many chips at once is fetched once.
 */
internal object GameIconImages {
  private const val MOST = 200

  /** Where each game's icon is, by game; `null`: not asked yet (or the asking failed: asked again by the next chip). */
  var paths by mutableStateOf<Map<String, String>?>(null)
    private set

  private var asking = false
  private val kept = LinkedHashMap<String, ImageBitmap>()
  private val loading = mutableMapOf<String, Deferred<ImageBitmap?>>()
  private val scope = MainScope()

  /** Asks which games have an icon, unless that is known or being asked. */
  fun ensure() {
    if (paths == null && !asking) refresh()
  }

  /** Asks again which games have an icon (one was uploaded or removed). */
  fun refresh() {
    asking = true
    scope.launch {
      when (val answer = call("GET", "api/gameicons", null, ListSerializer(GameIconRef.serializer()))) {
        is Answer.Ok -> paths = gameIcons(answer.value)
        is Answer.Failed -> Unit
      }
      asking = false
    }
  }

  fun cached(path: String): ImageBitmap? = kept.remove(path)?.also { kept[path] = it }

  /** The picture at [path], fetched and decoded unless it is kept; `null`: it can't be had (the chip shows initials). */
  suspend fun load(path: String): ImageBitmap? {
    cached(path)?.let { return it }
    val running = loading.getOrPut(path) {
      scope.async {
        val image = Platform.bytes(path)?.let { Platform.decodeImage(it) }
        loading.remove(path)
        if (image != null) {
          kept[path] = image
          while (kept.size > MOST) kept.remove(kept.keys.first())
        }
        image
      }
    }
    return running.await()
  }
}
