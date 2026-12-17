package us.tonystone.agneta

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File
import java.io.FileNotFoundException

/**
 * Hands the copy of the vault to the app it is sent with, by Bluetooth or
 * another, for that one time: only what is in the share folder, read only.
 */
class CopyProvider : ContentProvider() {
    companion object {
        // Android's Bluetooth sends only the types it knows, and this is the one
        // of them that other apps leave as it is.
        const val TYPE = "application/zip"

        private fun folder(context: Context) = File(context.cacheDir, "share").apply { mkdirs() }

        /** Puts the locked file in the share folder, the one before it goes. */
        fun offer(context: Context, name: String, data: ByteArray): Uri {
            folder(context).listFiles()?.forEach { it.delete() }
            File(folder(context), name).writeBytes(data)
            return Uri.parse("content://${context.packageName}.copy/$name")
        }
    }

    private fun fileOf(uri: Uri): File {
        val name = uri.lastPathSegment ?: throw FileNotFoundException()
        val file = File(folder(context!!), name)
        // nothing outside the share folder
        if (file.parentFile?.canonicalPath != folder(context!!).canonicalPath || !file.isFile) throw FileNotFoundException()
        return file
    }

    override fun onCreate() = true

    override fun getType(uri: Uri) = TYPE

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException("read only")
        return ParcelFileDescriptor.open(fileOf(uri), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor {
        val file = fileOf(uri)
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val row = columns.map {
            when (it) {
                OpenableColumns.DISPLAY_NAME -> file.name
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
