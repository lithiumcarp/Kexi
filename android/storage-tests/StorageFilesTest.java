package app.ruqiclass.carp;

import java.io.File;
import java.nio.file.Files;
import java.util.Arrays;

public final class StorageFilesTest {
    private static void check(boolean value, String message) {
        if (!value) throw new AssertionError(message);
    }
    private static File fixture(File parent, String name, int size, long timestamp) throws Exception {
        File file = new File(parent, name);
        file.getParentFile().mkdirs();
        Files.write(file.toPath(), new byte[size]);
        check(file.setLastModified(timestamp), "fixture timestamp");
        return file;
    }
    public static void main(String[] args) throws Exception {
        File base = Files.createTempDirectory("ruqiclass-storage-test").toFile();
        File cache = new File(base, "cache"), code = new File(base, "code_cache");
        File data = new File(base, "databases"), avatars = new File(base, "files/avatars");
        cache.mkdirs(); code.mkdirs(); data.mkdirs(); avatars.mkdirs();
        long now = System.currentTimeMillis(), old = now - 3 * StorageFiles.MIN_CACHE_AGE_MILLIS;
        File stale = fixture(cache, "network/stale.bin", 4096, old);
        File recent = fixture(cache, "network/current.bin", 256, now);
        File future = fixture(cache, "future.bin", 32, now + 100000);
        File unknownTime = fixture(cache, "unknown-time.bin", 16, 0);
        File imported = fixture(cache, "file_picker/old.csv", 128, old);
        File crop = fixture(cache, "avatar_crop.jpg", 64, old);
        File backup = fixture(cache, "backup/schedule.json", 512, old);
        File aiInCache = fixture(cache, "ruqiclass_ai.db-wal", 24, old);
        File compiled = fixture(cache, "runtime.dex", 48, old);
        File engine = fixture(cache, "flutter_engine/compiled.bin", 72, old);
        File shader = fixture(code, "shader.bin", 1024, old);
        File course = fixture(data, "ruqiclass.db", 4, old);
        File ai = fixture(data, "ruqiclass_ai.db", 8, old);
        File aiWal = fixture(data, "ruqiclass_ai.db-wal", 12, old);
        File avatar = fixture(avatars, "avatar-test.jpg", 4, old);
        byte[] original = Files.readAllBytes(course.toPath());
        long cacheSize = 4096 + 256 + 32 + 16 + 128 + 64 + 512 + 24 + 48 + 72;
        check(StorageFiles.bytes(cache) == cacheSize, "nested size");
        check(StorageFiles.bytesDistinct(Arrays.asList(base, cache, base, code)) == cacheSize + 1024 + 28,
            "overlapping roots counted once");
        check(StorageFiles.bytesExcluding(Arrays.asList(base, data), Arrays.asList(cache, code)) == 28,
            "cache excluded from measured user data");
        check(StorageFiles.clearableBytes(cache, now) == 4096, "eligible files use same policy as clear");
        long[] cleared = StorageFiles.clearDetailed(cache, now);
        check(cleared[0] == 4096 && cleared[1] == 0 && cleared[2] == cacheSize - 4096,
            "actual removed bytes, failures and safely retained bytes");
        check(!stale.exists() && recent.exists() && future.exists() && unknownTime.exists(),
            "recent, future and unknown timestamps retained");
        check(imported.exists() && crop.exists() && backup.exists() && aiInCache.exists(),
            "import, crop, backup and database cache files protected even when old");
        check(compiled.exists() && engine.exists(), "compiled runtime files outside code_cache protected");
        check(StorageFiles.clearDetailed(code, now)[0] == 0 && shader.exists(), "runtime code preserved");
        check(cache.isDirectory() && code.isDirectory(), "roots retained");
        check(Arrays.equals(original, Files.readAllBytes(course.toPath())) && ai.exists() && aiWal.exists(),
            "course, AI database and WAL preserved");
        check(avatar.exists(), "avatar preserved");
        check(StorageFiles.clearDetailed(cache, now)[0] == 0, "repeated clear harmless");
        boolean rejected = false;
        try { StorageFiles.clear(data); } catch (IllegalArgumentException expected) { rejected = true; }
        check(rejected, "non-cache root rejected");
        if (args.length > 0 && args[0].equals("symlink")) {
            File escape = new File(cache, "escape");
            Files.createSymbolicLink(escape.toPath(), data.toPath());
            check(StorageFiles.bytes(escape) == 0, "measurement does not follow root symlink");
            check(StorageFiles.bytes(cache) == cacheSize - 4096, "measurement does not follow child symlink");
            check(StorageFiles.clearDetailed(cache, now)[1] == 1 && course.exists(), "symlink target protected");
            Files.delete(escape.toPath());
            File parent = new File(base, "redirected"); parent.mkdirs();
            File fakeCache = new File(parent, "cache");
            Files.createSymbolicLink(fakeCache.toPath(), data.toPath());
            rejected = false;
            try { StorageFiles.clear(fakeCache); } catch (IllegalArgumentException expected) { rejected = true; }
            check(rejected && course.exists(), "redirected root rejected");
            Files.delete(fakeCache.toPath());
            File redirectedFolder = new File(cache, "network-link");
            Files.createSymbolicLink(redirectedFolder.toPath(), data.toPath());
            check(StorageFiles.clearableBytes(cache, now) == 0, "escaped child is never clearable");
            check(StorageFiles.clearDetailed(cache, now)[1] == 1 && aiWal.exists(), "escaped child kept");
            Files.delete(redirectedFolder.toPath());
        }
        System.out.println("PASS: distinct roots, exclusive user/cache accounting, stale cache removal, " +
            "recent/import/crop/backup/database/runtime preservation, repeat, roots" +
            (args.length > 0 ? ", root/child symlink protection" : ""));
        removeFixture(base);
    }
    private static void removeFixture(File file) {
        if (file.isDirectory()) for (File child : file.listFiles()) removeFixture(child);
        if (!file.delete()) throw new AssertionError("Fixture cleanup failed");
    }
}
