package app.ruqiclass.carp

import android.app.usage.StorageStatsManager
import android.content.Context
import android.os.Build
import android.os.Process
import java.io.File

/** Reports only this package; no usage-access permission or user input paths. */
class AppStorage(private val context: Context) {
    private fun storageContexts(): List<Context> = if (Build.VERSION.SDK_INT >= 24) {
        listOf(context, context.createDeviceProtectedStorageContext())
    } else listOf(context)

    private fun cacheRoots(): List<File> = StorageFiles.distinctRoots(
        storageContexts().map { it.cacheDir } + context.externalCacheDirs.filterNotNull()
    )

    private fun allCacheRoots(): List<File> = StorageFiles.distinctRoots(
        cacheRoots() + storageContexts().map { it.codeCacheDir }
    )

    private fun dataRoots(): List<File> = StorageFiles.distinctRoots(
        storageContexts().map { it.dataDir } +
            context.getExternalFilesDirs(null).filterNotNull() +
            context.externalCacheDirs.filterNotNull() + context.externalMediaDirs.filterNotNull()
    )

    private fun databaseFiles(name: String, suffixes: List<String>): List<File> =
        storageContexts().flatMap { storageContext ->
            val file = storageContext.getDatabasePath(name)
            suffixes.map { File(file.path + it) }
        }

    private fun databaseBytes(name: String): Long = StorageFiles.bytesDistinct(
        databaseFiles(name, listOf("", "-wal", "-shm", "-journal"))
    )

    fun read(): Map<String, Any> {
        val now = System.currentTimeMillis()
        val course = databaseBytes("ruqiclass.db")
        val preferences = databaseBytes("ruqiclass_preferences.db") + StorageFiles.bytesDistinct(
            storageContexts().map { File(it.dataDir, "shared_prefs") }
        )
        val avatars = StorageFiles.bytesDistinct(storageContexts().map { File(it.filesDir, "avatars") })
        val aiDatabase = StorageFiles.bytesDistinct(databaseFiles("ruqiclass_ai.db", listOf("")))
        val aiSupport = StorageFiles.bytesDistinct(databaseFiles("ruqiclass_ai.db", listOf("-wal", "-shm", "-journal")))
        val measuredCacheRoots = allCacheRoots()
        val measuredCache = StorageFiles.bytesDistinct(measuredCacheRoots)
        // System dataBytes is allocated accounting and already includes cache. It
        // cannot be used to infer a file category or subtracted by measured lengths.
        val measuredData = StorageFiles.bytesExcluding(dataRoots(), measuredCacheRoots)
        val clearableCache = minOf(measuredCache, cacheRoots().sumOf { StorageFiles.clearableBytes(it, now) })
        val measuredApp = StorageFiles.bytesDistinct(
            (listOf(context.applicationInfo.sourceDir) +
                (context.applicationInfo.splitSourceDirs?.toList() ?: emptyList()))
                .map { File(it) } + File(context.applicationInfo.nativeLibraryDir)
        )
        var app = measuredApp
        var data = measuredData + measuredCache
        var cache = measuredCache
        var estimated = true
        if (Build.VERSION.SDK_INT >= 26) {
            try {
                val manager = context.getSystemService(StorageStatsManager::class.java)
                val stats = manager.queryStatsForPackage(
                    context.applicationInfo.storageUuid, context.packageName, Process.myUserHandle()
                )
                app = stats.appBytes
                data = stats.dataBytes
                cache = stats.cacheBytes
                estimated = false
            } catch (_: Exception) {
                // Readable file lengths remain available when system accounting fails.
            }
        }
        return mapOf(
            "appBytes" to app, "dataBytes" to data, "cacheBytes" to cache,
            "courseBytes" to course, "preferencesBytes" to preferences,
            "avatarBytes" to avatars, "aiBytes" to aiDatabase + aiSupport,
            "aiDatabaseBytes" to aiDatabase, "aiSupportBytes" to aiSupport,
            "measuredDataBytes" to measuredData, "measuredCacheBytes" to measuredCache,
            "clearableCacheBytes" to clearableCache, "estimated" to estimated
        )
    }

    fun clearCache(): Map<String, Any> {
        var removedBytes = 0L
        var retainedBytes = 0L
        var failures = 0
        val now = System.currentTimeMillis()
        val roots = cacheRoots()
        for (root in roots) {
            try {
                val result = StorageFiles.clearDetailed(root, now)
                removedBytes += result[0]
                failures += result[1].toInt()
                retainedBytes += result[2]
            } catch (_: Exception) { failures++ }
        }
        // code_cache contains runtime compiled code; account for it but never clear it.
        try {
            retainedBytes += StorageFiles.bytesExcluding(storageContexts().map { it.codeCacheDir }, roots)
        } catch (_: Exception) { failures++ }
        // Return the operation result even if a later statistics refresh fails.
        return mapOf("removedBytes" to removedBytes, "failures" to failures, "retainedBytes" to retainedBytes)
    }
}
