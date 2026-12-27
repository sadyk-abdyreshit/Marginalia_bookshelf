package com.example.marginalia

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
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * Lets another app read ONE shared PDF. Only files that the user chose to
 * share are available, each through a random address.
 */
class ShareProvider : ContentProvider() {
    companion object {
        private val shared = ConcurrentHashMap<String, Pair<File, String>>()

        fun register(context: Context, file: File, name: String): Uri {
            val token = UUID.randomUUID().toString()
            shared[token] = Pair(file, name)
            return Uri.Builder()
                .scheme("content")
                .authority("${context.packageName}.share")
                .appendPath(token)
                .appendPath(name)
                .build()
        }
    }

    private fun entry(uri: Uri): Pair<File, String>? =
        uri.pathSegments.firstOrNull()?.let { shared[it] }

    override fun onCreate() = true

    override fun getType(uri: Uri) = "application/pdf"

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?
    ): Cursor? {
        val (file, name) = entry(uri) ?: return null
        val columns: Array<out String> =
            projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val cursor = MatrixCursor(columns)
        cursor.addRow(columns.map { column ->
            when (column) {
                OpenableColumns.DISPLAY_NAME -> name
                OpenableColumns.SIZE -> file.length()
                else -> null
            }
        })
        return cursor
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor? {
        if (mode != "r") throw SecurityException("Read only")
        val (file, _) = entry(uri) ?: throw FileNotFoundException()
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?
    ) = 0
}
