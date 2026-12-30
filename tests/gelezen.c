/* Writes down which files of the project a test looks at, for
 * tests/gelezen.slarp. It is loaded into every process of the test with
 * LD_PRELOAD and stands between the program and the C library.
 *
 * GELEZEN_ROOT is the project, GELEZEN_LOG the file to add to. A line is a
 * letter, a space and a path:
 *   R  opened to read      D  directory listed
 *   S  asked about, there  M  asked about or opened, not there
 *   W  written, made, renamed or removed
 */
#define _GNU_SOURCE
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define SLOTS 65536 /* a power of two; a full table only repeats lines */

static _Atomic uint64_t seen[SLOTS];

static int is_new(const char *line)
{
	uint64_t hash = 1469598103934665603u;
	for (const char *c = line; *c; c++)
		hash = (hash ^ (unsigned char)*c) * 1099511628211u;
	hash |= 1; /* 0 is an empty slot */
	for (int tried = 0; tried < 32; tried++) {
		uint64_t held = 0;
		_Atomic uint64_t *slot = &seen[(hash + tried) & (SLOTS - 1)];
		if (atomic_compare_exchange_strong(slot, &held, hash))
			return 1;
		if (held == hash)
			return 0;
	}
	return 1;
}

#define REAL(name) \
	static __typeof__(name) *real; \
	if (!real) \
		real = (__typeof__(name) *)dlsym(RTLD_NEXT, #name)

static int real_open(const char *path, int flags, mode_t mode)
{
	REAL(open);
	return real(path, flags, mode);
}

static void note(char kind, int folder, const char *path)
{
	static const char *root, *log;
	static int log_file = -1;
	if (!path || !*path)
		return;
	int kept = errno;
	if (!log) {
		root = getenv("GELEZEN_ROOT");
		log = getenv("GELEZEN_LOG");
	}
	if (!root || !log)
		return;
	char line[2 * PATH_MAX + 8], *full = line + 2;
	line[0] = kind;
	line[1] = ' ';
	size_t length = 0;
	if (path[0] != '/') {
		if (folder == AT_FDCWD) {
			if (!getcwd(full, PATH_MAX))
				return;
		} else {
			char link[64];
			snprintf(link, sizeof link, "/proc/self/fd/%d", folder);
			ssize_t got = readlink(link, full, PATH_MAX - 1);
			if (got < 0)
				goto done;
			full[got] = 0;
		}
		length = strlen(full);
		full[length++] = '/';
	}
	if (strlen(path) >= PATH_MAX)
		goto done;
	strcpy(full + length, path);
	if (strncmp(full, root, strlen(root)) != 0 || !is_new(line))
		goto done;
	strcat(line, "\n");
	if (log_file < 0)
		log_file = real_open(log, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
	/* One write a line: lines of other processes do not come in between. */
	if (log_file >= 0 && write(log_file, line, strlen(line)) < 0)
		abort(); /* a hole in the list would let a stale test pass */
done:
	errno = kept;
}

static char kind_of(int found, int writes)
{
	return writes ? 'W' : found ? 'R' : 'M';
}

#define OPENS(name) \
	int name(const char *path, int flags, ...) \
	{ \
		REAL(name); \
		va_list rest; \
		va_start(rest, flags); \
		mode_t mode = flags & (O_CREAT | O_TMPFILE) ? va_arg(rest, mode_t) : 0; \
		va_end(rest); \
		int file = real(path, flags, mode); \
		note(kind_of(file >= 0, flags & (O_WRONLY | O_RDWR | O_CREAT)), AT_FDCWD, path); \
		return file; \
	}
OPENS(open)
OPENS(open64)

#define OPENS_AT(name) \
	int name(int folder, const char *path, int flags, ...) \
	{ \
		REAL(name); \
		va_list rest; \
		va_start(rest, flags); \
		mode_t mode = flags & (O_CREAT | O_TMPFILE) ? va_arg(rest, mode_t) : 0; \
		va_end(rest); \
		int file = real(folder, path, flags, mode); \
		note(kind_of(file >= 0, flags & (O_WRONLY | O_RDWR | O_CREAT)), folder, path); \
		return file; \
	}
OPENS_AT(openat)
OPENS_AT(openat64)

#define FOPENS(name) \
	FILE *name(const char *path, const char *mode) \
	{ \
		REAL(name); \
		FILE *file = real(path, mode); \
		note(kind_of(file != NULL, strpbrk(mode, "wa+") != NULL), AT_FDCWD, path); \
		return file; \
	}
FOPENS(fopen)
FOPENS(fopen64)

DIR *opendir(const char *path)
{
	REAL(opendir);
	DIR *folder = real(path);
	note(folder ? 'D' : 'M', AT_FDCWD, path);
	return folder;
}

#define STATS(name, type) \
	int name(const char *path, struct type *about) \
	{ \
		REAL(name); \
		int failed = real(path, about); \
		note(failed ? 'M' : 'S', AT_FDCWD, path); \
		return failed; \
	}
STATS(stat, stat)
STATS(stat64, stat64)
STATS(lstat, stat)
STATS(lstat64, stat64)

#define STATS_AT(name, type) \
	int name(int folder, const char *path, struct type *about, int flags) \
	{ \
		REAL(name); \
		int failed = real(folder, path, about, flags); \
		note(failed ? 'M' : 'S', folder, path); \
		return failed; \
	}
STATS_AT(fstatat, stat)
STATS_AT(fstatat64, stat64)

int access(const char *path, int how)
{
	REAL(access);
	int failed = real(path, how);
	note(failed ? 'M' : 'S', AT_FDCWD, path);
	return failed;
}

int mkdir(const char *path, mode_t mode)
{
	REAL(mkdir);
	note('W', AT_FDCWD, path);
	return real(path, mode);
}

int unlink(const char *path)
{
	REAL(unlink);
	note('W', AT_FDCWD, path);
	return real(path);
}

int rename(const char *from, const char *to)
{
	REAL(rename);
	note('W', AT_FDCWD, from);
	note('W', AT_FDCWD, to);
	return real(from, to);
}
