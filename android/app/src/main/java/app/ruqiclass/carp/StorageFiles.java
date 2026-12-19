package app.ruqiclass.carp;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;

/** File-length accounting and conservative cleanup of Context-owned cache roots. */
public final class StorageFiles {
    public static final long MIN_CACHE_AGE_MILLIS = 24L * 60 * 60 * 1000;
    private StorageFiles() {}

    // Android may alias an ancestor (/data/data); the actual root must not be a link.
    private static File trustedRoot(File root) throws IOException {
        File absolute = root.getAbsoluteFile();
        File parent = absolute.getParentFile();
        File expected = parent == null ? absolute : new File(parent.getCanonicalFile(), absolute.getName());
        return absolute.getCanonicalFile().equals(expected) ? expected : null;
    }

    private static boolean contained(File file, File root) {
        return file.equals(root) || file.getPath().startsWith(root.getPath() + File.separator);
    }

    public static List<File> distinctRoots(List<File> roots) throws IOException {
        List<File> ordered = new ArrayList<>();
        for (File root : roots) {
            File trusted = trustedRoot(root);
            if (trusted != null) ordered.add(trusted);
        }
        Collections.sort(ordered, Comparator.comparingInt(file -> file.getPath().length()));
        List<File> result = new ArrayList<>();
        for (File candidate : ordered) {
            boolean covered = false;
            for (File root : result) if (contained(candidate, root)) { covered = true; break; }
            if (!covered) result.add(candidate);
        }
        return result;
    }

    public static long bytes(File root) throws IOException {
        File trusted = trustedRoot(root);
        return trusted == null ? 0 : measure(trusted, Collections.emptyList());
    }

    public static long bytesDistinct(List<File> roots) throws IOException {
        return bytesExcluding(roots, Collections.emptyList());
    }

    public static long bytesExcluding(List<File> roots, List<File> excluded) throws IOException {
        List<File> omissions = distinctRoots(excluded);
        long total = 0;
        for (File root : distinctRoots(roots)) total += measure(root, omissions);
        return total;
    }

    private static long measure(File file, List<File> excluded) throws IOException {
        if (!file.getCanonicalFile().equals(file.getAbsoluteFile())) return 0;
        for (File omission : excluded) if (contained(file, omission)) return 0;
        if (file.isFile()) return file.length();
        if (!file.exists()) return 0;
        File[] children = file.listFiles();
        if (children == null) throw new IOException("Cannot read storage directory");
        long total = 0;
        for (File child : children) total += measure(child, excluded);
        return total;
    }

    private static File cacheRoot(File root) throws IOException {
        if (!root.getName().equals("cache") && !root.getName().equals("code_cache")) {
            throw new IllegalArgumentException("Only cache directories may be cleared");
        }
        File trusted = trustedRoot(root);
        if (trusted == null) throw new IllegalArgumentException("Redirected cache root refused");
        return trusted;
    }

    /** Roots and runtime code are retained; the same policy powers preview and clear. */
    public static long clearableBytes(File root, long now) throws IOException {
        File trusted = cacheRoot(root);
        if (trusted.getName().equals("code_cache")) return 0;
        return visit(trusted, trusted, now, false, false, new long[] {0, 0, 0});
    }

    public static int clear(File root) throws IOException {
        return (int) clearDetailed(root)[1];
    }

    /** Returns deleted bytes, failures, and deliberately retained bytes. */
    public static long[] clearDetailed(File root) throws IOException {
        return clearDetailed(root, System.currentTimeMillis());
    }

    public static long[] clearDetailed(File root, long now) throws IOException {
        File trusted = cacheRoot(root);
        long[] result = {0, 0, 0};
        if (trusted.getName().equals("code_cache")) {
            result[2] = bytes(trusted);
            return result;
        }
        visit(trusted, trusted, now, true, false, result);
        return result;
    }

    private static boolean protectedName(String name) {
        String lower = name.toLowerCase(Locale.ROOT);
        // Picker paths may be used by an import flow long after their original mtime.
        return lower.contains("import") || lower.contains("export") || lower.contains("picker") ||
            lower.contains("crop") || lower.contains("backup") || lower.contains("avatar") ||
            lower.contains("database") || lower.contains("shared_pref") || lower.contains("secret") ||
            lower.contains("credential") || lower.contains("usage") || lower.contains("key") ||
            lower.equals("datastore") || lower.equals("code_cache") || lower.contains("flutter_engine") ||
            lower.contains("shader") || lower.endsWith(".dex") || lower.endsWith(".so") ||
            lower.endsWith(".aot") || lower.endsWith(".art") || lower.endsWith(".odex") ||
            lower.endsWith(".vdex") || lower.endsWith(".jit") || lower.endsWith(".dill") ||
            lower.endsWith(".snapshot") || lower.endsWith(".db") ||
            lower.contains(".db-") || lower.endsWith(".sqlite") || lower.contains(".sqlite-") ||
            lower.endsWith(".sqlite3") || lower.contains(".sqlite3-") ||
            lower.endsWith("-wal") || lower.endsWith("-shm") || lower.endsWith("-journal");
    }

    private static long visit(File file, File root, long now, boolean remove,
                              boolean protectedParent, long[] result) throws IOException {
        File resolved = file.getCanonicalFile();
        if (!resolved.equals(file.getAbsoluteFile()) || !contained(resolved, root) ||
            !root.getCanonicalFile().equals(root)) {
            if (remove) result[1]++;
            return 0;
        }
        boolean protect = protectedParent || (!file.equals(root) && protectedName(file.getName()));
        if (file.isDirectory()) {
            File[] children = file.listFiles();
            if (children == null) throw new IOException("Cannot read cache directory");
            long eligible = 0;
            for (File child : children) {
                try { eligible += visit(child, root, now, remove, protect, result); }
                catch (IOException | SecurityException error) {
                    if (!remove) throw error;
                    result[1]++;
                }
            }
            // Keep directories: a picker/import can still hold a directory reference.
            return eligible;
        }
        if (!file.isFile()) return 0;
        long size = file.length(), modified = file.lastModified();
        if (protect || modified <= 0 || modified > now || now - modified < MIN_CACHE_AGE_MILLIS) {
            if (remove) result[2] += size;
            return 0;
        }
        if (remove) {
            // Revalidate directly before deletion; no recursive deletion primitive is used.
            if (!file.getCanonicalFile().equals(file.getAbsoluteFile()) ||
                !root.getCanonicalFile().equals(root) || file.lastModified() != modified) {
                result[1]++;
                return 0;
            }
            if (file.delete()) result[0] += size;
            else if (file.exists()) result[1]++;
        }
        return size;
    }
}
