package us.tonystone.agneta

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileNotFoundException

/**
 * Hands the copy of the vault to the app it is sent with, by Bluetooth or
 * another, for that one time: only what is in the share folder, read only.
 * An attached file opened with another app goes the same way, from a folder
 * of its own that is emptied when Agneta is in sight again. The app's own
 * file, to give to somebody else, is read from where Android keeps it.
 */
class CopyProvider : ContentProvider() {
    companion object {
        // Android's Bluetooth sends only the types it knows, and this is the one
        // of them that other apps leave as it is.
        const val TYPE = "application/zip"
        const val APP_TYPE = "application/vnd.android.package-archive"

        private fun folder(context: Context) = File(context.cacheDir, "share").apply { mkdirs() }
        private fun opened(context: Context) = File(context.cacheDir, "opened").apply { mkdirs() }

        /** The file for one app to read, which takes the place of the one before. */
        fun openForView(context: Context, name: String, data: ByteArray): Uri {
            dropOpened(context)
            val safe = name.replace(Regex("[/\\\\\\u0000]"), "_").trimStart('.').ifEmpty { "file" }
            File(opened(context), safe).writeBytes(data)
            return Uri.parse("content://${context.packageName}.copy/opened/" + Uri.encode(safe))
        }

        fun dropOpened(context: Context) = opened(context).listFiles()?.forEach { file ->
            // overwritten first: a deleted file's blocks stay a while
            runCatching { file.writeBytes(ByteArray(file.length().toInt())) }
            file.delete()
        }

        fun typeOf(name: String) =
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase()) ?: "application/octet-stream"

        /** This app as it was installed, with its signature. */
        fun ownApp(context: Context): Uri = Uri.parse("content://${context.packageName}.copy/app/agneta-${BuildConfig.VERSION_NAME}.apk")

        /** Puts the locked file in the share folder, the one before it goes. */
        fun offer(context: Context, name: String, data: ByteArray): Uri {
            folder(context).listFiles()?.forEach { it.delete() }
            File(folder(context), name).writeBytes(data)
            return Uri.parse("content://${context.packageName}.copy/$name")
        }
    }

    private fun isOpened(uri: Uri) = uri.pathSegments.size == 2 && uri.pathSegments[0] == "opened"

    private fun isOwnApp(uri: Uri) = uri.pathSegments.size == 2 && uri.pathSegments[0] == "app"

    private fun fileOf(uri: Uri): File {
        if (isOwnApp(uri)) return File(context!!.applicationInfo.sourceDir)
        val name = uri.lastPathSegment ?: throw FileNotFoundException()
        val where = if (isOpened(uri)) opened(context!!) else folder(context!!)
        val file = File(where, name)
        // nothing outside the folder
        if (file.parentFile?.canonicalPath != where.canonicalPath || !file.isFile) throw FileNotFoundException()
        return file
    }

    override fun onCreate() = true

    override fun getType(uri: Uri) = when {
        isOwnApp(uri) -> APP_TYPE
        isOpened(uri) -> typeOf(uri.lastPathSegment ?: "")
        else -> TYPE
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException("read only")
        return ParcelFileDescriptor.open(fileOf(uri), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor {
        val file = fileOf(uri)
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val row = columns.map {
            when (it) {
                OpenableColumns.DISPLAY_NAME -> if (isOwnApp(uri)) uri.lastPathSegment else file.name
                OpenableColumns.SIZE -> file.length()
                else -> null
            }
        }
        return MatrixCursor(columns).apply { addRow(row) }
    }

    override fun insert(uri: Uri, values: ContentValues?) = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0
}
