package com.murajaah.hifz.murajaah_hifz

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.TimeZone
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val REQ_SAVE_BACKUP = 4101
        private const val REQ_PICK_BACKUP = 4102
        private const val REQ_PICK_AUTO_BACKUP_FOLDER = 4103
        private const val PREFS_BACKUP = "murajaah_backup_prefs"
        private const val KEY_TREE_URI = "auto_backup_tree_uri"
        private const val DEFAULT_FOLDER_NAME = "Muraja'ah"
        private const val DEFAULT_FILE_NAME = "murajaah_auto_backup.json"
    }

    private val backupExecutor = Executors.newSingleThreadExecutor()
    private var pendingBackupResult: MethodChannel.Result? = null
    private var pendingBackupContent: String? = null
    private var pendingFolderName: String = DEFAULT_FOLDER_NAME

    override fun onDestroy() {
        backupExecutor.shutdown()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "murajaah_hifz/device_info"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getLocalTimezone" -> result.success(TimeZone.getDefault().id)
                "getAppVersion" -> {
                    try {
                        @Suppress("DEPRECATION")
                        val info = packageManager.getPackageInfo(packageName, 0)
                        result.success(info.versionName ?: "1.0.1")
                    } catch (_: Exception) {
                        result.success("1.0.1")
                    }
                }
                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "murajaah_hifz/backup"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveBackupFile" -> {
                    val fileName = call.argument<String>("fileName") ?: "murajaah_backup.json"
                    val content = call.argument<String>("content") ?: ""
                    pendingBackupResult?.success(null)
                    pendingBackupResult = result
                    pendingBackupContent = content
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_SAVE_BACKUP)
                    } catch (e: Exception) {
                        pendingBackupResult = null
                        pendingBackupContent = null
                        result.error("SAVE_FAILED", e.message, null)
                    }
                }
                "pickBackupFile" -> {
                    pendingBackupResult?.success(null)
                    pendingBackupResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(
                            Intent.EXTRA_MIME_TYPES,
                            arrayOf("application/json", "text/plain", "application/octet-stream")
                        )
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_BACKUP)
                    } catch (e: Exception) {
                        pendingBackupResult = null
                        result.error("PICK_FAILED", e.message, null)
                    }
                }
                "pickAutoBackupFolder" -> {
                    pendingBackupResult?.success(null)
                    pendingBackupResult = result
                    pendingFolderName = call.argument<String>("folderName") ?: DEFAULT_FOLDER_NAME
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                        )
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_AUTO_BACKUP_FOLDER)
                    } catch (e: Exception) {
                        pendingBackupResult = null
                        result.error("FOLDER_PICK_FAILED", e.message, null)
                    }
                }
                "getAutoBackupFolder" -> {
                    val folderName = call.argument<String>("folderName") ?: DEFAULT_FOLDER_NAME
                    result.success(getAutoBackupFolderInfo(folderName))
                }
                "clearAutoBackupFolder" -> {
                    clearPersistedBackupFolder()
                    result.success(null)
                }
                "writeAutoBackup" -> {
                    val folderName = call.argument<String>("folderName") ?: DEFAULT_FOLDER_NAME
                    val fileName = call.argument<String>("fileName") ?: DEFAULT_FILE_NAME
                    val content = call.argument<String>("content") ?: ""
                    backupExecutor.execute {
                        val payload = performAutoBackup(folderName, fileName, content)
                        runOnUiThread { result.success(payload) }
                    }
                }
                "findExistingBackup" -> {
                    val folderName = call.argument<String>("folderName") ?: DEFAULT_FOLDER_NAME
                    val fileName = call.argument<String>("fileName") ?: DEFAULT_FILE_NAME
                    backupExecutor.execute {
                        val found = findExistingBackupContent(folderName, fileName)
                        runOnUiThread { result.success(found) }
                    }
                }
                "ensureBackupFolder" -> {
                    val folderName = call.argument<String>("folderName") ?: DEFAULT_FOLDER_NAME
                    backupExecutor.execute {
                        val label = ensurePublicBackupFolder(folderName)
                        runOnUiThread { result.success(label) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun backupPrefs() = getSharedPreferences(PREFS_BACKUP, Context.MODE_PRIVATE)

    private fun hasPersistedWritePermission(treeUri: Uri): Boolean {
        return contentResolver.persistedUriPermissions.any {
            it.uri == treeUri && it.isWritePermission
        }
    }

    private fun getDocumentDisplayName(docUri: Uri): String? {
        return try {
            contentResolver.query(
                docUri,
                arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun formatFolderLabel(treeUri: Uri, folderName: String): String {
        val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)
        val rootDocUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, rootDocId)
        val rootName = getDocumentDisplayName(rootDocUri)?.takeIf { it.isNotBlank() }
            ?: treeUri.lastPathSegment
            ?: "Selected Folder"
        return if (rootName.equals(folderName, ignoreCase = true)) {
            rootName
        } else {
            "$rootName/$folderName"
        }
    }

    private fun getAutoBackupFolderInfo(folderName: String): Map<String, Any?> {
        val rawUri = backupPrefs().getString(KEY_TREE_URI, null)
        if (rawUri.isNullOrBlank()) {
            return mapOf(
                "hasCustomFolder" to false,
                "displayName" to "Documents/$folderName",
                "hasWritePermission" to true
            )
        }
        val treeUri = Uri.parse(rawUri)
        val hasPerm = hasPersistedWritePermission(treeUri)
        val label = if (hasPerm) {
            try {
                formatFolderLabel(treeUri, folderName)
            } catch (_: Exception) {
                treeUri.lastPathSegment ?: "Selected Folder"
            }
        } else {
            treeUri.lastPathSegment ?: "Selected Folder"
        }
        return mapOf(
            "hasCustomFolder" to true,
            "displayName" to label,
            "hasWritePermission" to hasPerm
        )
    }

    private fun clearPersistedBackupFolder() {
        val prefs = backupPrefs()
        val oldRaw = prefs.getString(KEY_TREE_URI, null)
        if (!oldRaw.isNullOrBlank()) {
            try {
                contentResolver.releasePersistableUriPermission(
                    Uri.parse(oldRaw),
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (_: Exception) {
            }
        }
        prefs.edit().remove(KEY_TREE_URI).apply()
    }

    private fun findChildDocumentId(
        treeUri: Uri,
        parentDocId: String,
        displayName: String,
        wantDirectory: Boolean
    ): String? {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE
        )
        contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.getString(0) ?: continue
                val name = cursor.getString(1) ?: continue
                val mime = cursor.getString(2) ?: ""
                val isDir = mime == DocumentsContract.Document.MIME_TYPE_DIR
                if (wantDirectory && isDir && name.equals(displayName, ignoreCase = true)) {
                    return id
                }
                if (!wantDirectory && !isDir && name == displayName) {
                    return id
                }
            }
        }
        return null
    }

    private fun writeBytesToDocument(fileUri: Uri, bytes: ByteArray) {
        try {
            contentResolver.openOutputStream(fileUri, "wt")?.use { out ->
                out.write(bytes)
                out.flush()
            } ?: throw IllegalStateException("Could not open backup file for writing.")
        } catch (_: IllegalArgumentException) {
            contentResolver.openOutputStream(fileUri, "rwt")?.use { out ->
                out.write(bytes)
                out.flush()
            } ?: throw IllegalStateException("Could not open backup file for writing.")
        }
    }

    private fun ensurePublicBackupFolder(folderName: String): String {
        return try {
            @Suppress("DEPRECATION")
            val docsDir = Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_DOCUMENTS
            )
            val backupDir = File(docsDir, folderName)
            if (!backupDir.exists()) {
                backupDir.mkdirs()
            }
            "Documents/$folderName"
        } catch (_: Exception) {
            val baseDir = getExternalFilesDir(null) ?: filesDir
            val backupDir = File(baseDir, folderName)
            if (!backupDir.exists()) {
                backupDir.mkdirs()
            }
            "App Storage/$folderName"
        }
    }

    private fun writeToPublicDocuments(
        folderName: String,
        fileName: String,
        bytes: ByteArray
    ): String? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val relPath = "${Environment.DIRECTORY_DOCUMENTS}/$folderName/"
            val collection = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val selection =
                "${MediaStore.MediaColumns.DISPLAY_NAME} = ? AND ${MediaStore.MediaColumns.RELATIVE_PATH} = ?"
            val selectionArgs = arrayOf(fileName, relPath)
            var existingUri: Uri? = null
            contentResolver.query(
                collection,
                arrayOf(MediaStore.MediaColumns._ID),
                selection,
                selectionArgs,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val id = cursor.getLong(0)
                    existingUri = Uri.withAppendedPath(collection, id.toString())
                }
            }

            val targetUri = if (existingUri != null) {
                existingUri!!
            } else {
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                    put(MediaStore.MediaColumns.MIME_TYPE, "application/json")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, relPath)
                }
                contentResolver.insert(collection, values)
            } ?: return null

            writeBytesToDocument(targetUri, bytes)
            return "Documents/$folderName/$fileName"
        } else {
            @Suppress("DEPRECATION")
            val docsDir = Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_DOCUMENTS
            )
            val backupDir = File(docsDir, folderName)
            if (!backupDir.exists()) {
                backupDir.mkdirs()
            }
            val outFile = File(backupDir, fileName)
            outFile.writeBytes(bytes)
            return "Documents/$folderName/$fileName"
        }
    }

    private fun writeToAppStorage(
        folderName: String,
        fileName: String,
        bytes: ByteArray
    ): String {
        val publicLoc = try {
            writeToPublicDocuments(folderName, fileName, bytes)
        } catch (_: Exception) {
            null
        }
        if (publicLoc != null) return publicLoc

        val baseDir = getExternalFilesDir(null) ?: filesDir
        val backupDir = File(baseDir, folderName)
        if (!backupDir.exists()) {
            backupDir.mkdirs()
        }
        val outFile = File(backupDir, fileName)
        outFile.writeBytes(bytes)
        return "App Storage/$folderName/$fileName"
    }

    private fun findExistingBackupContent(
        folderName: String,
        fileName: String
    ): Map<String, Any?>? {
        // 1. Check persisted SAF folder if configured
        val rawUri = backupPrefs().getString(KEY_TREE_URI, null)
        if (!rawUri.isNullOrBlank()) {
            val treeUri = Uri.parse(rawUri)
            if (hasPersistedWritePermission(treeUri)) {
                try {
                    val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)
                    val rootDocUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, rootDocId)
                    val rootName = getDocumentDisplayName(rootDocUri)
                    val folderDocId = if (rootName != null && rootName.equals(folderName, ignoreCase = true)) {
                        rootDocId
                    } else {
                        findChildDocumentId(treeUri, rootDocId, folderName, wantDirectory = true)
                    }
                    if (folderDocId != null) {
                        val fileId = findChildDocumentId(treeUri, folderDocId, fileName, wantDirectory = false)
                        if (fileId != null) {
                            val fileUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, fileId)
                            val text = contentResolver.openInputStream(fileUri)?.use {
                                it.bufferedReader(Charsets.UTF_8).readText()
                            }
                            if (!text.isNullOrBlank()) {
                                return mapOf(
                                    "content" to text,
                                    "location" to "${formatFolderLabel(treeUri, folderName)}/$fileName"
                                )
                            }
                        }
                    }
                } catch (_: Exception) {
                }
            }
        }

        // 2. Check user-accessible Documents/Muraja'ah via MediaStore (Android 10+)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val relPath = "${Environment.DIRECTORY_DOCUMENTS}/$folderName/"
                val collection = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                val selection =
                    "${MediaStore.MediaColumns.DISPLAY_NAME} = ? AND ${MediaStore.MediaColumns.RELATIVE_PATH} = ?"
                val selectionArgs = arrayOf(fileName, relPath)
                contentResolver.query(
                    collection,
                    arrayOf(MediaStore.MediaColumns._ID),
                    selection,
                    selectionArgs,
                    "${MediaStore.MediaColumns.DATE_MODIFIED} DESC"
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val id = cursor.getLong(0)
                        val uri = Uri.withAppendedPath(collection, id.toString())
                        val text = contentResolver.openInputStream(uri)?.use {
                            it.bufferedReader(Charsets.UTF_8).readText()
                        }
                        if (!text.isNullOrBlank()) {
                            return mapOf(
                                "content" to text,
                                "location" to "Documents/$folderName/$fileName"
                            )
                        }
                    }
                }
            } catch (_: Exception) {
            }
        }

        // 3. Check direct public Documents/Muraja'ah file path
        try {
            @Suppress("DEPRECATION")
            val docsDir = Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_DOCUMENTS
            )
            val publicFile = File(File(docsDir, folderName), fileName)
            if (publicFile.exists() && publicFile.canRead()) {
                val text = publicFile.readText(Charsets.UTF_8)
                if (text.isNotBlank()) {
                    return mapOf(
                        "content" to text,
                        "location" to "Documents/$folderName/$fileName"
                    )
                }
            }
        } catch (_: Exception) {
        }

        // 4. Fallback to app storage
        try {
            val baseDir = getExternalFilesDir(null) ?: filesDir
            val localFile = File(File(baseDir, folderName), fileName)
            if (localFile.exists() && localFile.canRead()) {
                val text = localFile.readText(Charsets.UTF_8)
                if (text.isNotBlank()) {
                    return mapOf(
                        "content" to text,
                        "location" to "App Storage/$folderName/$fileName"
                    )
                }
            }
        } catch (_: Exception) {
        }

        return null
    }

    private fun performAutoBackup(
        folderName: String,
        fileName: String,
        content: String
    ): Map<String, Any?> {
        val bytes = content.toByteArray(Charsets.UTF_8)
        val rawUri = backupPrefs().getString(KEY_TREE_URI, null)

        if (!rawUri.isNullOrBlank()) {
            val treeUri = Uri.parse(rawUri)
            if (!hasPersistedWritePermission(treeUri)) {
                return try {
                    val fallbackLoc = writeToAppStorage(folderName, fileName, bytes)
                    mapOf(
                        "ok" to true,
                        "location" to fallbackLoc,
                        "usedCustomFolder" to false,
                        "permissionError" to true,
                        "errorMessage" to "Backup folder permission lost — saved to app $folderName folder. Re-select folder in Settings."
                    )
                } catch (e: Exception) {
                    mapOf(
                        "ok" to false,
                        "usedCustomFolder" to false,
                        "permissionError" to true,
                        "errorMessage" to "Backup folder permission lost and fallback failed: ${e.message}"
                    )
                }
            }

            try {
                val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)
                val rootDocUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, rootDocId)
                val rootName = getDocumentDisplayName(rootDocUri)
                val folderDocId: String
                val folderLabel: String

                if (rootName != null && rootName.equals(folderName, ignoreCase = true)) {
                    folderDocId = rootDocId
                    folderLabel = rootName
                } else {
                    val existingDirId = findChildDocumentId(
                        treeUri,
                        rootDocId,
                        folderName,
                        wantDirectory = true
                    )
                    val targetDirId = existingDirId ?: run {
                        val created = DocumentsContract.createDocument(
                            contentResolver,
                            rootDocUri,
                            DocumentsContract.Document.MIME_TYPE_DIR,
                            folderName
                        ) ?: throw IllegalStateException("Could not create $folderName folder.")
                        DocumentsContract.getDocumentId(created)
                    }
                    folderDocId = targetDirId
                    val prefix = rootName?.takeIf { it.isNotBlank() } ?: "Selected Folder"
                    folderLabel = "$prefix/$folderName"
                }

                val folderDocUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, folderDocId)
                val existingFileId = findChildDocumentId(
                    treeUri,
                    folderDocId,
                    fileName,
                    wantDirectory = false
                )
                val fileUri = if (existingFileId != null) {
                    DocumentsContract.buildDocumentUriUsingTree(treeUri, existingFileId)
                } else {
                    DocumentsContract.createDocument(
                        contentResolver,
                        folderDocUri,
                        "application/json",
                        fileName
                    ) ?: throw IllegalStateException("Could not create backup file.")
                }

                writeBytesToDocument(fileUri, bytes)
                return mapOf(
                    "ok" to true,
                    "location" to "$folderLabel/$fileName",
                    "usedCustomFolder" to true,
                    "permissionError" to false
                )
            } catch (e: Exception) {
                val isPerm = e is SecurityException
                return try {
                    val fallbackLoc = writeToAppStorage(folderName, fileName, bytes)
                    mapOf(
                        "ok" to true,
                        "location" to fallbackLoc,
                        "usedCustomFolder" to false,
                        "permissionError" to isPerm,
                        "errorMessage" to "Could not write to selected folder (${e.message ?: "error"}) — saved to app $folderName folder."
                    )
                } catch (fallbackErr: Exception) {
                    mapOf(
                        "ok" to false,
                        "usedCustomFolder" to false,
                        "permissionError" to isPerm,
                        "errorMessage" to "Auto-backup failed: ${fallbackErr.message ?: e.message}"
                    )
                }
            }
        }

        return try {
            val location = writeToAppStorage(folderName, fileName, bytes)
            mapOf(
                "ok" to true,
                "location" to location,
                "usedCustomFolder" to false,
                "permissionError" to false
            )
        } catch (e: Exception) {
            mapOf(
                "ok" to false,
                "usedCustomFolder" to false,
                "permissionError" to false,
                "errorMessage" to "Auto-backup failed: ${e.message}"
            )
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_SAVE_BACKUP) {
            val callback = pendingBackupResult
            val content = pendingBackupContent
            pendingBackupResult = null
            pendingBackupContent = null
            if (callback == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }
            val uri: Uri = data.data!!
            try {
                contentResolver.openOutputStream(uri, "wt")?.use { out ->
                    out.write((content ?: "").toByteArray(Charsets.UTF_8))
                    out.flush()
                } ?: throw IllegalStateException("Could not open destination file.")
                callback.success(uri.lastPathSegment ?: uri.toString())
            } catch (e: Exception) {
                callback.error("WRITE_FAILED", e.message, null)
            }
            return
        }

        if (requestCode == REQ_PICK_BACKUP) {
            val callback = pendingBackupResult
            pendingBackupResult = null
            if (callback == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }
            val uri: Uri = data.data!!
            try {
                val text = contentResolver.openInputStream(uri)?.use { input ->
                    input.bufferedReader(Charsets.UTF_8).readText()
                } ?: throw IllegalStateException("Could not read selected file.")
                callback.success(text)
            } catch (e: Exception) {
                callback.error("READ_FAILED", e.message, null)
            }
            return
        }

        if (requestCode == REQ_PICK_AUTO_BACKUP_FOLDER) {
            val callback = pendingBackupResult
            val folderName = pendingFolderName
            pendingBackupResult = null
            if (callback == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }
            val treeUri: Uri = data.data!!
            try {
                val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                contentResolver.takePersistableUriPermission(treeUri, flags)

                val prefs = backupPrefs()
                val oldRaw = prefs.getString(KEY_TREE_URI, null)
                if (!oldRaw.isNullOrBlank() && oldRaw != treeUri.toString()) {
                    try {
                        contentResolver.releasePersistableUriPermission(Uri.parse(oldRaw), flags)
                    } catch (_: Exception) {
                    }
                }
                prefs.edit().putString(KEY_TREE_URI, treeUri.toString()).apply()
                callback.success(formatFolderLabel(treeUri, folderName))
            } catch (e: Exception) {
                callback.error("FOLDER_PERMISSION_FAILED", e.message, null)
            }
            return
        }

        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }
}
