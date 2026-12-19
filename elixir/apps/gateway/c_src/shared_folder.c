/*
 * shared_folder: the gateway's hands in a folder Archipelago's user writes into too (Randogeddon.Gateway.SharedFolder;
 * the Kotlin gateway's SharedFiles.kt). That user runs third-party APWorld code, which can put a symbolic link (or a
 * FIFO, a directory) where the gateway expects its file, and swap it between a look and a use. So nothing here follows
 * a link below the root: each folder is opened one name at a time (openat with O_NOFOLLOW | O_DIRECTORY), a file is
 * read only when it is a regular one (looked at without following, opened O_NOFOLLOW | O_NONBLOCK, looked at again),
 * written only as a new file (O_CREAT | O_EXCL, which never follows a link) that is then renamed over the old one, and
 * a tree is deleted without entering a link, at most MAX_DEPTH levels deep. The root itself is trusted (as in Kotlin:
 * a folder that user can't replace, its parent not its to write); it is opened O_DIRECTORY | O_NOFOLLOW.
 *
 * Linux only, C17 and libc. Run by the gateway as an Erlang Port, {packet, 4}: each request is one frame on standard
 * input, each answer one frame on standard output, one answer per request, in order. Standard input's end ends it.
 *
 * Every integer is big-endian. A text is u16 length + bytes (no NUL). A root is an absolute path; a name is relative
 * to it: parts between single '/', none empty, "." or "..", each at most 255 bytes, all of it at most 4096.
 *
 * Requests (u8 operation, then its fields):
 *   1 STAT       root, name                        -> attributes (of the name itself, a link is not followed)
 *   2 LIST       root, folder (may be empty)       -> u32 count, then per entry: text name, attributes
 *   3 OPEN_READ  root, name                        -> u32 handle, u64 size (a regular file only)
 *   4 READ       u32 handle, u32 max               -> the next bytes, at most max (none: its end)
 *   5 PREAD      u32 handle, u64 offset, u32 count -> the bytes at offset, at most count (fewer: its end)
 *   6 CLOSE      u32 handle                        -> nothing (a handle to write: its temporary file is deleted)
 *   7 OPEN_WRITE root, name                        -> u32 handle (the new file <name>.new, whatever was there gone)
 *   8 WRITE      u32 handle, bytes (the rest)      -> nothing
 *   9 COMMIT     u32 handle                        -> nothing (closed, renamed over name; the handle is gone)
 *  10 MKDIR      root, name (may be empty)         -> nothing (each level made where missing, opened unfollowed)
 *  11 MOVE       root, folder, text from, text to  -> nothing (a rename in one folder, of whatever is there)
 *  12 DELETE     root, name                        -> nothing (a tree, without entering a link; nothing there: ok)
 *  13 GIVE       root, name, u32 gid, u16 mode     -> nothing (a regular file or a folder: group (0xFFFFFFFF: kept)
 *                                                     and mode set where they differ; anything else is left)
 * Attributes: u8 type (1 regular file, 2 folder, 3 link, 4 other), u64 size, i64 mtime seconds, u32 mtime
 * nanoseconds, u16 mode (the permission bits with setuid, setgid, sticky), u32 gid.
 *
 * Answers: u8 0 and the operation's answer, or u8 1 and the reason in lowercase ASCII: an errno's name as Erlang
 * names it (enoent, eloop, enotdir, ...; "errno_<n>" for others), or not_regular, bad_name, bad_request, bad_handle,
 * too_many_handles, too_large. A frame it can't take (longer than MAX_REQUEST, cut off) ends it: the gateway starts it
 * again.
 */
#define _XOPEN_SOURCE 700
#define _FILE_OFFSET_BITS 64

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

/* The most read or written at once, and the largest request (a WRITE of a chunk, or four texts) */
#define CHUNK ((size_t)256 * 1024)
#define MAX_REQUEST (CHUNK + (size_t)16 * 1024)
/* The largest answer (a LIST of a folder with very many entries) */
#define MAX_ANSWER ((size_t)16 * 1024 * 1024)
#define MAX_PATH_LEN 4096
#define MAX_PART_LEN 255
/* How deep a tree is deleted at most: Archipelago's output is a few levels; deeper is left (SharedFiles.kt) */
#define MAX_DEPTH 64
#define MAX_HANDLES 128
/* What the gateway writes: its own to write, the processes' group's to read (before the umask) */
#define WRITTEN_MODE 0640
#define KEEP_GROUP UINT32_MAX

enum operation {
  OP_STAT = 1,
  OP_LIST = 2,
  OP_OPEN_READ = 3,
  OP_READ = 4,
  OP_PREAD = 5,
  OP_CLOSE = 6,
  OP_OPEN_WRITE = 7,
  OP_WRITE = 8,
  OP_COMMIT = 9,
  OP_MKDIR = 10,
  OP_MOVE = 11,
  OP_DELETE = 12,
  OP_GIVE = 13,
};

static const struct {
  int code;
  const char *name;
} ERRNO_NAMES[] = {
    {ENOENT, "enoent"},   {ELOOP, "eloop"},   {ENOTDIR, "enotdir"},     {EISDIR, "eisdir"},
    {EEXIST, "eexist"},   {EACCES, "eacces"}, {EPERM, "eperm"},         {ENOSPC, "enospc"},
    {EFBIG, "efbig"},     {EBUSY, "ebusy"},   {ENOTEMPTY, "enotempty"}, {EROFS, "erofs"},
    {EXDEV, "exdev"},     {EMFILE, "emfile"}, {ENAMETOOLONG, "enametoolong"},
    {ENFILE, "enfile"},   {EIO, "eio"},       {EINVAL, "einval"},       {EDQUOT, "edquot"},
    {ENOMEM, "enomem"},   {EAGAIN, "eagain"}, {ENXIO, "enxio"},         {ETXTBSY, "etxtbsy"},
};

/* The answer being built: grown as needed up to MAX_ANSWER */
static unsigned char *answer;
static size_t answer_len;
static size_t answer_cap;

static bool reserve(size_t n) {
  if (n > MAX_ANSWER - answer_len) {
    return false;
  }
  size_t need = answer_len + n;
  if (need <= answer_cap) {
    return true;
  }
  size_t cap = answer_cap;
  while (cap < need) {
    cap = cap > MAX_ANSWER / 2 ? MAX_ANSWER : cap * 2;
  }
  unsigned char *grown = realloc(answer, cap);
  if (grown == NULL) {
    return false;
  }
  answer = grown;
  answer_cap = cap;
  return true;
}

static bool put_bytes(const void *bytes, size_t n) {
  if (!reserve(n)) {
    return false;
  }
  if (n > 0) {
    memcpy(answer + answer_len, bytes, n);
  }
  answer_len += n;
  return true;
}

static bool put_be(uint64_t value, int size) {
  unsigned char bytes[8];
  for (int i = 0; i < size; i++) {
    bytes[i] = (unsigned char)(value >> (8 * (size - 1 - i)));
  }
  return put_bytes(bytes, (size_t)size);
}

static void ok(void) {
  answer_len = 0;
  (void)put_be(0, 1);
}

static void fail(const char *reason) {
  answer_len = 0;
  (void)put_be(1, 1);
  (void)put_bytes(reason, strlen(reason));
}

static void fail_errno(int code) {
  for (size_t i = 0; i < sizeof ERRNO_NAMES / sizeof ERRNO_NAMES[0]; i++) {
    if (ERRNO_NAMES[i].code == code) {
      fail(ERRNO_NAMES[i].name);
      return;
    }
  }
  char reason[32];
  (void)snprintf(reason, sizeof reason, "errno_%d", code);
  fail(reason);
}

/* A request being read */
struct cursor {
  const unsigned char *at;
  size_t left;
};

static bool take_be(struct cursor *c, int size, uint64_t *out) {
  if (c->left < (size_t)size) {
    return false;
  }
  uint64_t value = 0;
  for (int i = 0; i < size; i++) {
    value = (value << 8) | c->at[i];
  }
  c->at += size;
  c->left -= (size_t)size;
  *out = value;
  return true;
}

/* A text into out (room bytes, its NUL included): no longer, no NUL inside */
static bool take_text(struct cursor *c, char *out, size_t room) {
  uint64_t len;
  if (!take_be(c, 2, &len) || len >= room || c->left < len) {
    return false;
  }
  if (len > 0 && memchr(c->at, '\0', (size_t)len) != NULL) {
    return false;
  }
  memcpy(out, c->at, (size_t)len);
  out[len] = '\0';
  c->at += len;
  c->left -= (size_t)len;
  return true;
}

static bool is_dot_part(const char *part, size_t len) {
  return (len == 1 && part[0] == '.') || (len == 2 && part[0] == '.' && part[1] == '.');
}

/* A name below the root (empty only where may_be_empty): parts between single '/', none empty, "." or ".." */
static bool valid_name(const char *name, bool may_be_empty) {
  if (name[0] == '\0') {
    return may_be_empty;
  }
  const char *part = name;
  for (;;) {
    const char *end = strchr(part, '/');
    size_t len = end != NULL ? (size_t)(end - part) : strlen(part);
    if (len == 0 || len > MAX_PART_LEN || is_dot_part(part, len)) {
      return false;
    }
    if (end == NULL) {
      return true;
    }
    part = end + 1;
  }
}

static bool valid_part(const char *part) { return valid_name(part, false) && strchr(part, '/') == NULL; }

/*
 * The folder `folder` below `root` (empty: the root itself), each level opened without following a link (a link is
 * ELOOP, anything but a folder ENOTDIR, and a FIFO is never opened: O_DIRECTORY refuses it first). -1 and errno.
 */
static int open_folder(const char *root, const char *folder) {
  int fd = open(root, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) {
    return -1;
  }
  char part[MAX_PART_LEN + 1];
  const char *at = folder;
  while (*at != '\0') {
    const char *end = strchr(at, '/');
    size_t len = end != NULL ? (size_t)(end - at) : strlen(at);
    if (len > MAX_PART_LEN) {
      (void)close(fd);
      errno = ENAMETOOLONG;
      return -1;
    }
    memcpy(part, at, len);
    part[len] = '\0';
    int sub = openat(fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    int saved = errno;
    (void)close(fd);
    if (sub < 0) {
      errno = saved;
      return -1;
    }
    fd = sub;
    at = end != NULL ? end + 1 : at + len;
  }
  return fd;
}

/* What a request names: its root, and the name split into its folder and its last part */
struct target {
  char root[MAX_PATH_LEN + 1];
  char folder[MAX_PATH_LEN + 1];
  char leaf[MAX_PART_LEN + 1];
};

static bool take_root(struct cursor *c, char *root) {
  return take_text(c, root, MAX_PATH_LEN + 1) && root[0] == '/';
}

/* Root and name (not empty); false and an answer already given where they can't be taken */
static bool take_target(struct cursor *c, struct target *t) {
  char name[MAX_PATH_LEN + 1];
  if (!take_root(c, t->root) || !take_text(c, name, sizeof name)) {
    fail("bad_request");
    return false;
  }
  if (!valid_name(name, false)) {
    fail("bad_name");
    return false;
  }
  const char *slash = strrchr(name, '/');
  const char *leaf = slash != NULL ? slash + 1 : name;
  size_t folder_len = slash != NULL ? (size_t)(slash - name) : 0;
  size_t leaf_len = strlen(leaf);
  // Both are within their bounds for a valid name: checked again, for the copies
  if (folder_len > MAX_PATH_LEN || leaf_len > MAX_PART_LEN) {
    fail("bad_name");
    return false;
  }
  memcpy(t->folder, name, folder_len);
  t->folder[folder_len] = '\0';
  memcpy(t->leaf, leaf, leaf_len);
  t->leaf[leaf_len] = '\0';
  return true;
}

static uint8_t type_of(mode_t mode) {
  if (S_ISREG(mode)) {
    return 1;
  }
  if (S_ISDIR(mode)) {
    return 2;
  }
  return S_ISLNK(mode) ? 3 : 4;
}

static bool put_attributes(const struct stat *st) {
  return put_be(type_of(st->st_mode), 1) && put_be((uint64_t)st->st_size, 8) &&
         put_be((uint64_t)(int64_t)st->st_mtim.tv_sec, 8) && put_be((uint64_t)st->st_mtim.tv_nsec, 4) &&
         put_be((uint64_t)(st->st_mode & 07777), 2) && put_be((uint64_t)st->st_gid, 4);
}

/* Open files, by handle: the slot in the low 8 bits, the slot's generation above (a closed handle stays closed) */
struct handle {
  bool used;
  bool writing;
  uint32_t generation;
  int fd;
  int folder_fd;
  char name[MAX_PART_LEN + 1];
  char temp[MAX_PART_LEN + 1];
};

static struct handle handles[MAX_HANDLES];

static int free_slot(void) {
  for (int i = 0; i < MAX_HANDLES; i++) {
    if (!handles[i].used) {
      return i;
    }
  }
  return -1;
}

static uint32_t handle_id(int slot) { return (handles[slot].generation << 8) | (uint32_t)slot; }

static struct handle *find_handle(uint64_t id) {
  uint64_t slot = id & 0xFF;
  if (slot >= MAX_HANDLES) {
    return NULL;
  }
  struct handle *h = &handles[slot];
  return h->used && h->generation == ((id >> 8) & 0xFFFFFF) ? h : NULL;
}

static void release(struct handle *h) {
  if (h->writing) {
    (void)close(h->fd);
    (void)unlinkat(h->folder_fd, h->temp, 0);
    (void)close(h->folder_fd);
  } else {
    (void)close(h->fd);
  }
  h->used = false;
  h->generation = (h->generation + 1) & 0xFFFFFF;
}

static int delete_entry(int folder_fd, const char *name, int depth);

/*
 * Everything in the folder `name` of folder_fd deleted, as far as it goes (Kotlin's runCatching around it): the
 * folder's own deletion says whether it went.
 */
static void empty_folder(int folder_fd, const char *name, int depth) {
  int sub = openat(folder_fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (sub < 0) {
    return;
  }
  DIR *dir = fdopendir(sub);
  if (dir == NULL) {
    (void)close(sub);
    return;
  }
  for (;;) {
    errno = 0;
    struct dirent *entry = readdir(dir);
    if (entry == NULL) {
      break;
    }
    if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
      continue;
    }
    if (delete_entry(dirfd(dir), entry->d_name, depth + 1) < 0) {
      break;
    }
  }
  (void)closedir(dir);
}

/* `name` in folder_fd deleted: a file (or a link, a FIFO) itself, a folder with what is in it; nothing there: 0 */
static int delete_entry(int folder_fd, const char *name, int depth) {
  struct stat st;
  if (fstatat(folder_fd, name, &st, AT_SYMLINK_NOFOLLOW) < 0) {
    return errno == ENOENT ? 0 : -1;
  }
  if (!S_ISDIR(st.st_mode)) {
    return unlinkat(folder_fd, name, 0);
  }
  if (depth < MAX_DEPTH) {
    empty_folder(folder_fd, name, depth);
  }
  if (unlinkat(folder_fd, name, AT_REMOVEDIR) == 0) {
    return 0;
  }
  int saved = errno;
  // Swapped for a file or a link meanwhile: that goes instead
  if (fstatat(folder_fd, name, &st, AT_SYMLINK_NOFOLLOW) == 0 && !S_ISDIR(st.st_mode)) {
    return unlinkat(folder_fd, name, 0);
  }
  errno = saved;
  return -1;
}

static struct target target;

static void op_stat(struct cursor *c) {
  if (!take_target(c, &target)) {
    return;
  }
  int folder_fd = open_folder(target.root, target.folder);
  if (folder_fd < 0) {
    fail_errno(errno);
    return;
  }
  struct stat st;
  int result = fstatat(folder_fd, target.leaf, &st, AT_SYMLINK_NOFOLLOW);
  int saved = errno;
  (void)close(folder_fd);
  if (result < 0) {
    fail_errno(saved);
    return;
  }
  ok();
  (void)put_attributes(&st);
}

static void op_list(struct cursor *c) {
  char folder[MAX_PATH_LEN + 1];
  if (!take_root(c, target.root) || !take_text(c, folder, sizeof folder) || c->left != 0) {
    fail("bad_request");
    return;
  }
  if (!valid_name(folder, true)) {
    fail("bad_name");
    return;
  }
  int fd = open_folder(target.root, folder);
  if (fd < 0) {
    fail_errno(errno);
    return;
  }
  DIR *dir = fdopendir(fd);
  if (dir == NULL) {
    int saved = errno;
    (void)close(fd);
    fail_errno(saved);
    return;
  }
  ok();
  bool fits = put_be(0, 4);
  uint32_t count = 0;
  int error = 0;
  while (fits) {
    errno = 0;
    struct dirent *entry = readdir(dir);
    if (entry == NULL) {
      error = errno;
      break;
    }
    if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
      continue;
    }
    struct stat st;
    if (fstatat(dirfd(dir), entry->d_name, &st, AT_SYMLINK_NOFOLLOW) < 0) {
      // Gone meanwhile: not listed
      if (errno == ENOENT) {
        continue;
      }
      error = errno;
      break;
    }
    size_t len = strlen(entry->d_name);
    fits = put_be(len, 2) && put_bytes(entry->d_name, len) && put_attributes(&st);
    count++;
  }
  (void)closedir(dir);
  if (error != 0) {
    fail_errno(error);
  } else if (!fits) {
    fail("too_large");
  } else {
    for (int i = 0; i < 4; i++) {
      answer[1 + i] = (unsigned char)(count >> (8 * (3 - i)));
    }
  }
}

static void op_open_read(struct cursor *c) {
  if (!take_target(c, &target)) {
    return;
  }
  if (c->left != 0) {
    fail("bad_request");
    return;
  }
  int slot = free_slot();
  if (slot < 0) {
    fail("too_many_handles");
    return;
  }
  int folder_fd = open_folder(target.root, target.folder);
  if (folder_fd < 0) {
    fail_errno(errno);
    return;
  }
  struct stat st;
  // A FIFO is refused before it is opened; one swapped in after this look doesn't block the open (O_NONBLOCK)
  if (fstatat(folder_fd, target.leaf, &st, AT_SYMLINK_NOFOLLOW) < 0) {
    int saved = errno;
    (void)close(folder_fd);
    fail_errno(saved);
    return;
  }
  if (!S_ISREG(st.st_mode)) {
    (void)close(folder_fd);
    fail("not_regular");
    return;
  }
  int fd = openat(folder_fd, target.leaf, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_NOCTTY | O_CLOEXEC);
  int saved = errno;
  (void)close(folder_fd);
  if (fd < 0) {
    fail_errno(saved);
    return;
  }
  if (fstat(fd, &st) < 0 || !S_ISREG(st.st_mode)) {
    (void)close(fd);
    fail("not_regular");
    return;
  }
  struct handle *h = &handles[slot];
  h->used = true;
  h->writing = false;
  h->fd = fd;
  h->folder_fd = -1;
  ok();
  (void)(put_be(handle_id(slot), 4) && put_be((uint64_t)st.st_size, 8));
}

static ssize_t read_retrying(int fd, unsigned char *into, size_t n) {
  ssize_t got;
  do {
    got = read(fd, into, n);
  } while (got < 0 && errno == EINTR);
  return got;
}

static void op_read(struct cursor *c) {
  uint64_t id;
  uint64_t max;
  if (!take_be(c, 4, &id) || !take_be(c, 4, &max) || c->left != 0 || max > CHUNK) {
    fail("bad_request");
    return;
  }
  struct handle *h = find_handle(id);
  if (h == NULL || h->writing) {
    fail("bad_handle");
    return;
  }
  ok();
  if (!reserve((size_t)max)) {
    fail("too_large");
    return;
  }
  ssize_t got = read_retrying(h->fd, answer + answer_len, (size_t)max);
  if (got < 0) {
    fail_errno(errno);
    return;
  }
  answer_len += (size_t)got;
}

static void op_pread(struct cursor *c) {
  uint64_t id;
  uint64_t offset;
  uint64_t count;
  if (!take_be(c, 4, &id) || !take_be(c, 8, &offset) || !take_be(c, 4, &count) || c->left != 0 || count > CHUNK ||
      offset > (uint64_t)INT64_MAX - CHUNK) {
    fail("bad_request");
    return;
  }
  struct handle *h = find_handle(id);
  if (h == NULL || h->writing) {
    fail("bad_handle");
    return;
  }
  ok();
  if (!reserve((size_t)count)) {
    fail("too_large");
    return;
  }
  size_t done = 0;
  while (done < count) {
    ssize_t got = pread(h->fd, answer + answer_len + done, (size_t)count - done, (off_t)(offset + done));
    if (got < 0 && errno == EINTR) {
      continue;
    }
    if (got < 0) {
      fail_errno(errno);
      return;
    }
    if (got == 0) {
      break;
    }
    done += (size_t)got;
  }
  answer_len += done;
}

static void op_close(struct cursor *c) {
  uint64_t id;
  if (!take_be(c, 4, &id) || c->left != 0) {
    fail("bad_request");
    return;
  }
  struct handle *h = find_handle(id);
  if (h == NULL) {
    fail("bad_handle");
    return;
  }
  release(h);
  ok();
}

static void op_open_write(struct cursor *c) {
  if (!take_target(c, &target)) {
    return;
  }
  if (c->left != 0) {
    fail("bad_request");
    return;
  }
  size_t len = strlen(target.leaf);
  if (len + 4 > MAX_PART_LEN) {
    fail_errno(ENAMETOOLONG);
    return;
  }
  int slot = free_slot();
  if (slot < 0) {
    fail("too_many_handles");
    return;
  }
  struct handle *h = &handles[slot];
  memcpy(h->name, target.leaf, len + 1);
  memcpy(h->temp, target.leaf, len);
  memcpy(h->temp + len, ".new", 5);
  int folder_fd = open_folder(target.root, target.folder);
  if (folder_fd < 0) {
    fail_errno(errno);
    return;
  }
  // Whatever had the temporary name goes first, unfollowed (a link, a folder put there)
  if (delete_entry(folder_fd, h->temp, 0) < 0 && errno != ENOENT) {
    int saved = errno;
    (void)close(folder_fd);
    fail_errno(saved);
    return;
  }
  int fd = openat(folder_fd, h->temp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_NOCTTY | O_CLOEXEC, WRITTEN_MODE);
  if (fd < 0) {
    int saved = errno;
    (void)close(folder_fd);
    fail_errno(saved);
    return;
  }
  h->used = true;
  h->writing = true;
  h->fd = fd;
  h->folder_fd = folder_fd;
  ok();
  (void)put_be(handle_id(slot), 4);
}

static void op_write(struct cursor *c) {
  uint64_t id;
  if (!take_be(c, 4, &id)) {
    fail("bad_request");
    return;
  }
  struct handle *h = find_handle(id);
  if (h == NULL || !h->writing) {
    fail("bad_handle");
    return;
  }
  while (c->left > 0) {
    ssize_t done = write(h->fd, c->at, c->left);
    if (done < 0 && errno == EINTR) {
      continue;
    }
    if (done < 0) {
      fail_errno(errno);
      return;
    }
    c->at += done;
    c->left -= (size_t)done;
  }
  ok();
}

static void op_commit(struct cursor *c) {
  uint64_t id;
  if (!take_be(c, 4, &id) || c->left != 0) {
    fail("bad_request");
    return;
  }
  struct handle *h = find_handle(id);
  if (h == NULL || !h->writing) {
    fail("bad_handle");
    return;
  }
  int error = 0;
  if (close(h->fd) < 0) {
    error = errno;
  } else if (renameat(h->folder_fd, h->temp, h->folder_fd, h->name) < 0) {
    error = errno;
  }
  if (error != 0) {
    (void)unlinkat(h->folder_fd, h->temp, 0);
  }
  (void)close(h->folder_fd);
  h->used = false;
  h->generation = (h->generation + 1) & 0xFFFFFF;
  if (error != 0) {
    fail_errno(error);
  } else {
    ok();
  }
}

static void op_mkdir(struct cursor *c) {
  char name[MAX_PATH_LEN + 1];
  if (!take_root(c, target.root) || !take_text(c, name, sizeof name) || c->left != 0) {
    fail("bad_request");
    return;
  }
  if (!valid_name(name, true)) {
    fail("bad_name");
    return;
  }
  int fd = open(target.root, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) {
    fail_errno(errno);
    return;
  }
  char part[MAX_PART_LEN + 1];
  const char *at = name;
  while (*at != '\0') {
    const char *end = strchr(at, '/');
    size_t len = end != NULL ? (size_t)(end - at) : strlen(at);
    if (len > MAX_PART_LEN) {
      (void)close(fd);
      fail("bad_name");
      return;
    }
    memcpy(part, at, len);
    part[len] = '\0';
    // Made in the folder opened, never through a path: then opened as it is now (a link fails here)
    int sub = -1;
    if (mkdirat(fd, part, 0777) == 0 || errno == EEXIST) {
      sub = openat(fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    }
    int saved = errno;
    (void)close(fd);
    if (sub < 0) {
      fail_errno(saved);
      return;
    }
    fd = sub;
    at = end != NULL ? end + 1 : at + len;
  }
  (void)close(fd);
  ok();
}

static void op_move(struct cursor *c) {
  char folder[MAX_PATH_LEN + 1];
  char from[MAX_PART_LEN + 1];
  char to[MAX_PART_LEN + 1];
  if (!take_root(c, target.root) || !take_text(c, folder, sizeof folder) || !take_text(c, from, sizeof from) ||
      !take_text(c, to, sizeof to) || c->left != 0) {
    fail("bad_request");
    return;
  }
  if (!valid_name(folder, true) || !valid_part(from) || !valid_part(to)) {
    fail("bad_name");
    return;
  }
  int folder_fd = open_folder(target.root, folder);
  if (folder_fd < 0) {
    fail_errno(errno);
    return;
  }
  int result = renameat(folder_fd, from, folder_fd, to);
  int saved = errno;
  (void)close(folder_fd);
  if (result < 0) {
    fail_errno(saved);
  } else {
    ok();
  }
}

static void op_delete(struct cursor *c) {
  if (!take_target(c, &target)) {
    return;
  }
  if (c->left != 0) {
    fail("bad_request");
    return;
  }
  int folder_fd = open_folder(target.root, target.folder);
  if (folder_fd < 0) {
    if (errno == ENOENT) {
      ok();
    } else {
      fail_errno(errno);
    }
    return;
  }
  int result = delete_entry(folder_fd, target.leaf, 0);
  int saved = errno;
  (void)close(folder_fd);
  if (result < 0 && saved != ENOENT) {
    fail_errno(saved);
  } else {
    ok();
  }
}

/* Group and mode of the open fd where they differ (the group first: a change of it can clear setgid) */
static int give_fd(int fd, const struct stat *st, uint64_t gid, uint64_t mode) {
  if (gid != KEEP_GROUP && (uint64_t)st->st_gid != gid && fchown(fd, (uid_t)-1, (gid_t)gid) < 0) {
    return -1;
  }
  struct stat now;
  if (fstat(fd, &now) < 0) {
    return -1;
  }
  if ((uint64_t)(now.st_mode & 07777) != mode && fchmod(fd, (mode_t)mode) < 0) {
    return -1;
  }
  return 0;
}

static void op_give(struct cursor *c) {
  if (!take_target(c, &target)) {
    return;
  }
  uint64_t gid;
  uint64_t mode;
  if (!take_be(c, 4, &gid) || !take_be(c, 2, &mode) || c->left != 0 || mode > 07777) {
    fail("bad_request");
    return;
  }
  int folder_fd = open_folder(target.root, target.folder);
  if (folder_fd < 0) {
    fail_errno(errno);
    return;
  }
  struct stat st;
  if (fstatat(folder_fd, target.leaf, &st, AT_SYMLINK_NOFOLLOW) < 0) {
    int saved = errno;
    (void)close(folder_fd);
    fail_errno(saved);
    return;
  }
  // A link is left as it is, and so is anything but a file or a folder (a FIFO, which an open could wait on)
  if (!S_ISREG(st.st_mode) && !S_ISDIR(st.st_mode)) {
    (void)close(folder_fd);
    ok();
    return;
  }
  int fd = openat(folder_fd, target.leaf, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_NOCTTY | O_CLOEXEC);
  int saved = errno;
  (void)close(folder_fd);
  if (fd < 0) {
    fail_errno(saved);
    return;
  }
  int result = 0;
  if (fstat(fd, &st) < 0) {
    result = -1;
  } else if (S_ISREG(st.st_mode) || S_ISDIR(st.st_mode)) {
    result = give_fd(fd, &st, gid, mode);
  }
  saved = errno;
  (void)close(fd);
  if (result < 0) {
    fail_errno(saved);
  } else {
    ok();
  }
}

static void handle_request(const unsigned char *request, size_t len) {
  struct cursor c = {request, len};
  uint64_t op;
  if (!take_be(&c, 1, &op)) {
    fail("bad_request");
    return;
  }
  switch (op) {
  case OP_STAT:
    op_stat(&c);
    break;
  case OP_LIST:
    op_list(&c);
    break;
  case OP_OPEN_READ:
    op_open_read(&c);
    break;
  case OP_READ:
    op_read(&c);
    break;
  case OP_PREAD:
    op_pread(&c);
    break;
  case OP_CLOSE:
    op_close(&c);
    break;
  case OP_OPEN_WRITE:
    op_open_write(&c);
    break;
  case OP_WRITE:
    op_write(&c);
    break;
  case OP_COMMIT:
    op_commit(&c);
    break;
  case OP_MKDIR:
    op_mkdir(&c);
    break;
  case OP_MOVE:
    op_move(&c);
    break;
  case OP_DELETE:
    op_delete(&c);
    break;
  case OP_GIVE:
    op_give(&c);
    break;
  default:
    fail("bad_request");
    break;
  }
}

/* 1: n bytes read; 0: the input ended before the first; -1: it ended within them, or failed */
static int read_exact(unsigned char *into, size_t n) {
  size_t done = 0;
  while (done < n) {
    ssize_t got = read_retrying(STDIN_FILENO, into + done, n - done);
    if (got < 0) {
      return -1;
    }
    if (got == 0) {
      return done == 0 ? 0 : -1;
    }
    done += (size_t)got;
  }
  return 1;
}

static bool write_all(const unsigned char *bytes, size_t n) {
  size_t done = 0;
  while (done < n) {
    ssize_t put = write(STDOUT_FILENO, bytes + done, n - done);
    if (put < 0 && errno == EINTR) {
      continue;
    }
    if (put < 0) {
      return false;
    }
    done += (size_t)put;
  }
  return true;
}

static unsigned char request[MAX_REQUEST];

int main(void) {
  // A gateway gone is a failed write, not a signal
  struct sigaction ignore;
  memset(&ignore, 0, sizeof ignore);
  ignore.sa_handler = SIG_IGN;
  if (sigemptyset(&ignore.sa_mask) < 0 || sigaction(SIGPIPE, &ignore, NULL) < 0) {
    return 1;
  }
  answer_cap = CHUNK + 64;
  answer = malloc(answer_cap);
  if (answer == NULL) {
    return 1;
  }
  for (;;) {
    unsigned char header[4];
    int got = read_exact(header, sizeof header);
    if (got == 0) {
      return 0;
    }
    if (got < 0) {
      return 2;
    }
    size_t len = ((size_t)header[0] << 24) | ((size_t)header[1] << 16) | ((size_t)header[2] << 8) | header[3];
    if (len > MAX_REQUEST || (len > 0 && read_exact(request, len) != 1)) {
      return 3;
    }
    handle_request(request, len);
    unsigned char size[4] = {(unsigned char)(answer_len >> 24), (unsigned char)(answer_len >> 16),
                             (unsigned char)(answer_len >> 8), (unsigned char)answer_len};
    if (!write_all(size, sizeof size) || !write_all(answer, answer_len)) {
      return 4;
    }
  }
}
