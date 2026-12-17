package us.tonystone.agneta

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri

/** Reads the QR code a site shows for an authenticator app from a screenshot or another flat picture. */
object CodePicture {
    private const val MOST = 2400

    /** From a picture that was taken before. On a thread of its own. */
    fun read(context: Context, where: Uri): List<String> {
        fun <T> open(act: (java.io.InputStream) -> T) = (context.contentResolver.openInputStream(where) ?: throw VaultException("The picture cannot be read.")).use(act)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        open { BitmapFactory.decodeStream(it, null, bounds) }
        var part = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / part > MOST) part *= 2
        val bitmap = open { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = part; inPreferredConfig = Bitmap.Config.ARGB_8888 }) }
            ?: throw VaultException("This is no picture the phone can read.")
        val (w, h) = bitmap.width to bitmap.height
        val gray = ByteArray(w * h)
        val line = IntArray(w)
        for (y in 0 until h) {
            bitmap.getPixels(line, 0, w, 0, y, w, 1)
            for (x in 0 until w) {
                val p = line[x]
                // what is clear counts as white
                val a = p ushr 24
                val g = ((p shr 16 and 255) * 77 + (p shr 8 and 255) * 151 + (p and 255) * 28) shr 8
                gray[y * w + x] = ((g * a + 255 * (255 - a)) / 255).toByte()
            }
        }
        bitmap.recycle()
        return Vault.scan(gray, w, h)
    }
}
