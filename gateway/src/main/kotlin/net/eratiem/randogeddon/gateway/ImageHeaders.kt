package net.eratiem.randogeddon.gateway

/** What an image's first bytes say: its kind (media type, file ending) and its size in pixels. */
internal data class ImageInfo(val type: String, val ending: String, val width: Int, val height: Int)

/**
 * The kind and size of the image in [bytes], read from its header by hand (the gateway is a native image: no
 * `javax.imageio`, no AWT): PNG (its IHDR), JPEG (its first SOF), GIF (its logical screen), WebP (VP8, VP8L, VP8X). Told
 * by the bytes, never by a file's name; `null`: none of these, or a header that doesn't hold together.
 */
internal fun imageInfo(bytes: ByteArray): ImageInfo? = runCatching {
  when {
    startsWith(bytes, PNG) -> png(bytes)
    bytes.size >= 3 && u8(bytes, 0) == 0xFF && u8(bytes, 1) == 0xD8 && u8(bytes, 2) == 0xFF -> jpeg(bytes)
    startsWith(bytes, "GIF87a".encodeToByteArray()) || startsWith(bytes, "GIF89a".encodeToByteArray()) ->
      sized("image/gif", "gif", le16(bytes, 6), le16(bytes, 8))
    bytes.size >= 16 && ascii(bytes, 0, 4) == "RIFF" && ascii(bytes, 8, 4) == "WEBP" -> webp(bytes)
    else -> null
  }
}.getOrNull()

private val PNG = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)

/** The IHDR chunk comes first, right after the signature: its length, its type, then width and height. */
private fun png(bytes: ByteArray): ImageInfo? {
  if (ascii(bytes, 12, 4) != "IHDR") return null
  return sized("image/png", "png", be32(bytes, 16), be32(bytes, 20))
}

/**
 * The markers after SOI, each `FF xx` with a length (but the few without one), until a start of frame (`C0` to `CF`,
 * not `C4`, `C8`, `CC`): its height, then its width.
 */
private fun jpeg(bytes: ByteArray): ImageInfo? {
  var at = 2
  while (at + 4 <= bytes.size) {
    if (u8(bytes, at) != 0xFF) return null
    val marker = u8(bytes, at + 1)
    when {
      // Fill bytes before a marker
      marker == 0xFF -> { at++; continue }
      // Markers without a length: TEM, RST0 to RST7, SOI
      marker == 0x01 || marker in 0xD0..0xD8 -> { at += 2; continue }
      // The end, or the scan before any frame
      marker == 0xD9 || marker == 0xDA -> return null
    }
    val length = be16(bytes, at + 2)
    if (length < 2) return null
    if (marker in 0xC0..0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
      if (at + 9 > bytes.size) return null
      return sized("image/jpeg", "jpg", be16(bytes, at + 7), be16(bytes, at + 5))
    }
    at += 2 + length
  }
  return null
}

/** The first chunk after `WEBP` says how: lossy (`VP8 `), lossless (`VP8L`) or extended (`VP8X`, the canvas). */
private fun webp(bytes: ByteArray): ImageInfo? = when (ascii(bytes, 12, 4)) {
  // The frame tag (3 bytes), the start code 9D 01 2A, then 14 bits of width and of height
  "VP8 " -> if (u8(bytes, 23) == 0x9D && u8(bytes, 24) == 0x01 && u8(bytes, 25) == 0x2A) {
    sized("image/webp", "webp", le16(bytes, 26) and 0x3FFF, le16(bytes, 28) and 0x3FFF)
  } else null
  // The signature 2F, then width - 1 and height - 1 in 14 bits each
  "VP8L" -> if (u8(bytes, 20) == 0x2F) {
    val bits = u8(bytes, 21) or (u8(bytes, 22) shl 8) or (u8(bytes, 23) shl 16) or (u8(bytes, 24) shl 24)
    sized("image/webp", "webp", (bits and 0x3FFF) + 1, ((bits ushr 14) and 0x3FFF) + 1)
  } else null
  // Flags (4 bytes), then the canvas's width - 1 and height - 1 in 24 bits each
  "VP8X" -> sized("image/webp", "webp", le24(bytes, 24) + 1, le24(bytes, 27) + 1)
  else -> null
}

private fun sized(type: String, ending: String, width: Int, height: Int): ImageInfo? =
  if (width > 0 && height > 0) ImageInfo(type, ending, width, height) else null

private fun startsWith(bytes: ByteArray, prefix: ByteArray) =
  bytes.size >= prefix.size && prefix.indices.all { bytes[it] == prefix[it] }

private fun u8(bytes: ByteArray, at: Int): Int = bytes[at].toInt() and 0xFF
private fun be16(bytes: ByteArray, at: Int): Int = (u8(bytes, at) shl 8) or u8(bytes, at + 1)
private fun be32(bytes: ByteArray, at: Int): Int = (be16(bytes, at) shl 16) or be16(bytes, at + 2)
private fun le16(bytes: ByteArray, at: Int): Int = u8(bytes, at) or (u8(bytes, at + 1) shl 8)
private fun le24(bytes: ByteArray, at: Int): Int = le16(bytes, at) or (u8(bytes, at + 2) shl 16)
private fun ascii(bytes: ByteArray, at: Int, length: Int): String =
  if (at + length > bytes.size) "" else String(CharArray(length) { bytes[at + it].toInt().toChar() })
