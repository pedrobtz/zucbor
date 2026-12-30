/* The test mull-runner runs for mutation.yaml (roadmap Stage 9): the R-free
 * check phase against answers it knows, so a mutant of zmp_walk.c,
 * zmp_head.c or zmp_status.c is killed when it changes one. Surviving is
 * not enough: the program exits non-zero when
 *
 *   - a valid encoding of the test suite stops passing, in any mode, or
 *     stops consuming exactly its bytes as exactly one object;
 *   - a proper prefix of one stops being truncation at an offset inside
 *     it, or a stream over it stops ending cleanly before it;
 *   - two encodings back to back stop being a sequence of two;
 *   - an object Python's msgpack wrote stops passing (as a sequence, for
 *     the one stream among them);
 *   - a hostile input, a guard's input or a limit at its boundary gets
 *     another status, offset, item count or length;
 *   - a map's duplicate goes unseen, or keys distinct by value or by kind
 *     become one, in a map sorted by insertion or by merge;
 *   - the plan stops holding each container's element count;
 *   - the status list stops naming each status once, in order.
 *
 * Every input is checked from a copy followed by bytes of 0xc1, the
 * reserved byte, so a mutant that reads past the end meets a fault it
 * would not otherwise report.
 *
 * The hostile answers are the ones test-limits.R, test-validate.R,
 * test-stream.R and tools/msgpack/run-mutation-check assert through R and the
 * probe. Run from the package root:
 *
 *   mutation_check [suite.tsv [python.tsv]]
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "zmp_check.h"

void zmp_arena_reset(void);

static int failures = 0;

#define EXPECT(cond, ...) do {                                         \
        if (!(cond)) {                                                 \
            failures++;                                                \
            if (failures <= 20) {                                      \
                fprintf(stderr, "FAIL: ");                             \
                fprintf(stderr, __VA_ARGS__);                          \
                fputc('\n', stderr);                                   \
            }                                                          \
        }                                                              \
    } while (0)

#define PAD 16

/* The check, with its answer as text: "ok <items> <consumed>" or
 * "<status> <offset>"; with counts, a pass is followed by the plan's
 * element counts. max_size is a stream's bytes per object. */
static const char *check_text(const uint8_t *d, size_t n, int mode, int dup,
                              int depth, uint64_t items, size_t max_size, int counts)
{
    static char out[512];
    uint8_t *copy = malloc(n + PAD);
    if (!copy)
        exit(2);
    if (n)
        memcpy(copy, d, n);
    memset(copy + n, 0xc1, PAD);
    zmp_check_opts o;
    o.max_depth = depth;
    o.max_items = items;
    o.duplicate_keys = dup;
    o.mode = mode;
    o.max_size = max_size;
    zmp_plan plan;
    zmp_fault fault;
    if (zmp_check(copy, n, &o, &plan, &fault)) {
        snprintf(out, sizeof out, "%s %.0f", fault.status ? fault.status : "(null)",
                 fault.offset);
    } else {
        int k = snprintf(out, sizeof out, "ok %zu %zu", plan.n_items, plan.consumed);
        for (size_t i = 0; counts && i < plan.n && k < (int) sizeof out - 24; i++)
            k += snprintf(out + k, sizeof out - (size_t) k, "%s%zu", i ? " " : ": ",
                          plan.counts[i]);
    }
    zmp_arena_reset();
    free(copy);
    return out;
}

static const char *answer(const uint8_t *d, size_t n, int mode, int dup,
                          int depth, uint64_t items)
{
    return check_text(d, n, mode, dup, depth, items, SIZE_MAX, 0);
}

static const char *ok_answer(size_t items, size_t consumed)
{
    static char out[64];
    snprintf(out, sizeof out, "ok %zu %zu", items, consumed);
    return out;
}

static size_t from_hex(const char *h, uint8_t *out, size_t cap)
{
    size_t n = 0;
    int hi = -1;
    for (; *h; h++) {
        int v;
        if (*h >= '0' && *h <= '9') v = *h - '0';
        else if (*h >= 'a' && *h <= 'f') v = *h - 'a' + 10;
        else if (*h >= 'A' && *h <= 'F') v = *h - 'A' + 10;
        else continue;
        if (hi < 0) {
            hi = v;
        } else {
            if (n == cap) {
                fprintf(stderr, "mutation_check: hex longer than %zu bytes\n", cap);
                exit(2);
            }
            out[n++] = (uint8_t) (hi * 16 + v);
            hi = -1;
        }
    }
    return n;
}

/* ---- the statuses ---------------------------------------------------- */

static void check_statuses(void)
{
    static const char *const want[] = {
        ZMP_ERR_TRUNCATED, ZMP_ERR_RESERVED, ZMP_ERR_TRAILING,
        ZMP_ERR_INVALID_UTF8, ZMP_ERR_TIMESTAMP_LENGTH, ZMP_ERR_TIMESTAMP_NANOS,
        ZMP_ERR_DUPLICATE_KEY, ZMP_ERR_DEPTH_LIMIT, ZMP_ERR_ITEM_LIMIT,
        ZMP_ERR_SIZE_LIMIT, ZMP_ERR_CELL_LIMIT, ZMP_ERR_NUL_IN_STR,
        ZMP_ERR_STRING_TOO_LONG, ZMP_ERR_BIG_INTEGER, ZMP_ERR_KEY_COLLISION,
        ZMP_ERR_UNSUPPORTED_TYPE, ZMP_ERR_UNREPRESENTABLE, ZMP_ERR_INVALID_VALUE,
    };
    size_t n = sizeof want / sizeof want[0];
    EXPECT(zmp_status_count() == n, "zmp_status_count() is %zu, not %zu",
           zmp_status_count(), n);
    for (size_t i = 0; i < n; i++) {
        const char *s = zmp_status_at(i);
        EXPECT(s && strcmp(s, want[i]) == 0, "status %zu is %s, not %s", i,
               s ? s : "NULL", want[i]);
    }
    EXPECT(zmp_status_at(n) == NULL, "zmp_status_at(%zu) is not NULL", n);
    EXPECT(zmp_status_is_limit(8), "status 8 is a limit");
    EXPECT(!zmp_status_is_limit(3), "status 3 is not a limit");
    EXPECT(!zmp_status_is_limit(12), "status 12 is not a limit");
    EXPECT(zmp_status_is_limit(7) && zmp_status_is_limit(10), "statuses 7 and 10 are limits");
    EXPECT(!zmp_status_is_limit(6) && !zmp_status_is_limit(11), "statuses 6 and 11 are not limits");
}

/* ---- the fixtures ---------------------------------------------------- */

/* The cells of a TSV row, split in place on tabs. */
static int split(char *line, char **cells, int max)
{
    int n = 0;
    line[strcspn(line, "\r\n")] = '\0';
    cells[n++] = line;
    for (char *p = line; *p && n < max; p++) {
        if (*p == '\t') {
            *p = '\0';
            cells[n++] = p + 1;
        }
    }
    return n;
}

static int column(char **cells, int n, const char *name)
{
    for (int i = 0; i < n; i++)
        if (strcmp(cells[i], name) == 0)
            return i;
    return -1;
}

static uint8_t buf[1 << 16], pair[1 << 17];

static void check_valid(const char *where, const uint8_t *d, size_t n)
{
    const char *whole = ok_answer(1, n);
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 0, 256, 1000000), whole) == 0,
           "%s: %s, not %s", where, answer(d, n, ZMP_MODE_ONE, 0, 256, 1000000), whole);
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 1, ZMP_MAX_DEPTH_CAP, UINT64_MAX), whole) == 0,
           "%s: relaxed: %s", where, answer(d, n, ZMP_MODE_ONE, 1, ZMP_MAX_DEPTH_CAP, UINT64_MAX));
    EXPECT(strcmp(answer(d, n, ZMP_MODE_SEQ, 0, 256, 1000000), whole) == 0,
           "%s: as a sequence: %s", where, answer(d, n, ZMP_MODE_SEQ, 0, 256, 1000000));
    EXPECT(strcmp(answer(d, n, ZMP_MODE_PREFIX, 0, 256, 1000000), whole) == 0,
           "%s: as a prefix: %s", where, answer(d, n, ZMP_MODE_PREFIX, 0, 256, 1000000));
    EXPECT(strcmp(answer(d, n, ZMP_MODE_STREAM, 0, 256, 1000000), whole) == 0,
           "%s: as a stream: %s", where, answer(d, n, ZMP_MODE_STREAM, 0, 256, 1000000));

    /* Followed by a reserved byte: a prefix stops before it, one object
     * does not. */
    memcpy(pair, d, n);
    pair[n] = 0xc1;
    EXPECT(strcmp(answer(pair, n + 1, ZMP_MODE_PREFIX, 0, 256, 1000000), whole) == 0,
           "%s: prefix before 0xc1: %s", where, answer(pair, n + 1, ZMP_MODE_PREFIX, 0, 256, 1000000));
    char trailing[64];
    snprintf(trailing, sizeof trailing, "%s %zu", ZMP_ERR_TRAILING, n);
    EXPECT(strcmp(answer(pair, n + 1, ZMP_MODE_ONE, 0, 256, 1000000), trailing) == 0,
           "%s: one object before 0xc1: %s", where, answer(pair, n + 1, ZMP_MODE_ONE, 0, 256, 1000000));

    /* Twice, back to back. */
    memcpy(pair + n, d, n);
    const char *two = ok_answer(2, 2 * n);
    EXPECT(strcmp(answer(pair, 2 * n, ZMP_MODE_SEQ, 0, 256, 1000000), two) == 0,
           "%s: twice as a sequence: %s", where, answer(pair, 2 * n, ZMP_MODE_SEQ, 0, 256, 1000000));
    EXPECT(strcmp(answer(pair, 2 * n, ZMP_MODE_STREAM, 0, 256, 1000000), two) == 0,
           "%s: twice as a stream: %s", where, answer(pair, 2 * n, ZMP_MODE_STREAM, 0, 256, 1000000));

    /* Every proper prefix is truncation, at the start of an object that
     * begins inside the prefix or at its end, and a stream over it ends
     * cleanly, before the object. */
    for (size_t k = 0; k < n; k++) {
        const char *got = answer(d, k, ZMP_MODE_ONE, 0, 256, 1000000);
        size_t sl = strlen(ZMP_ERR_TRUNCATED);
        char *end = NULL;
        double at = strncmp(got, ZMP_ERR_TRUNCATED " ", sl + 1) == 0 ? strtod(got + sl + 1, &end) : -1;
        EXPECT(end && *end == '\0' && at >= 0 && at <= (double) k,
               "%s: prefix of %zu bytes: %s", where, k, got);
        EXPECT(strcmp(answer(d, k, ZMP_MODE_STREAM, 0, 256, 1000000), "ok 0 0") == 0,
               "%s: stream over a prefix of %zu bytes: %s", where, k,
               answer(d, k, ZMP_MODE_STREAM, 0, 256, 1000000));
    }
}

static int check_file(const char *path, int python)
{
    FILE *f = fopen(path, "r");
    if (!f) {
        perror(path);
        exit(2);
    }
    static char line[1 << 18];
    char *cells[16];
    int hex = -1, name = -1, rows = 0;
    if (fgets(line, sizeof line, f)) {
        int n = split(line, cells, 16);
        hex = column(cells, n, "hex");
        name = column(cells, n, "name");
    }
    if (hex < 0) {
        fprintf(stderr, "mutation_check: %s has no hex column\n", path);
        exit(2);
    }
    while (fgets(line, sizeof line, f)) {
        int n = split(line, cells, 16);
        if (n <= hex || !*cells[hex])
            continue;
        size_t len = from_hex(cells[hex], buf, sizeof buf);
        char where[128];
        snprintf(where, sizeof where, "%s row %d", path, rows + 1);
        if (!python) {
            check_valid(where, buf, len);
        } else if (name >= 0 && n > name && strstr(cells[name], "stream")) {
            EXPECT(strncmp(answer(buf, len, ZMP_MODE_SEQ, 0, 256, 1000000), "ok ", 3) == 0,
                   "%s: the stream: %s", where, answer(buf, len, ZMP_MODE_SEQ, 0, 256, 1000000));
            EXPECT(strncmp(answer(buf, len, ZMP_MODE_ONE, 0, 256, 1000000),
                           ZMP_ERR_TRAILING " ", strlen(ZMP_ERR_TRAILING) + 1) == 0,
                   "%s: the stream as one object: %s", where,
                   answer(buf, len, ZMP_MODE_ONE, 0, 256, 1000000));
        } else {
            EXPECT(strcmp(answer(buf, len, ZMP_MODE_ONE, 0, 256, 1000000), ok_answer(1, len)) == 0,
                   "%s: %s", where, answer(buf, len, ZMP_MODE_ONE, 0, 256, 1000000));
        }
        rows++;
    }
    fclose(f);
    return rows;
}

/* ---- the hostile inputs and the limits ------------------------------- */

typedef struct {
    const char *hex;
    int mode, dup, depth;
    uint64_t items;
    const char *want;
    size_t size;            /* a stream's max_size; 0 for none */
} hostile_case;

#define D 256
#define I 1000000

static const hostile_case cases[] = {
    /* Design section 15's list, as tools/msgpack/fuzz-seeds.py writes it. */
    {"dd ff ff ff ff", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 0", 0},
    {"df ff ff ff ff", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 0", 0},
    {"db ff ff ff ff 61 62", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 0", 0},
    {"c6 ff ff ff ff", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 0", 0},
    {"c9 ff ff ff ff 01", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 0", 0},
    {"c1", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_RESERVED 0", 0},
    {"91 c1", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_RESERVED 1", 0},
    {"c7 05 ff 01 02 03 04 05", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TIMESTAMP_LENGTH 0", 0},
    {"d7 ff ee 6b 28 00 00 00 00 00", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TIMESTAMP_NANOS 0", 0},
    {"c7 0c ff 3b 9a ca 00 00 00 00 00 00 00 00 00", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TIMESTAMP_NANOS 0", 0},
    {"83 01 c0 cc 01 c0 cd 00 01 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 3", 0},
    {"82 ca 3f 80 00 00 c0 cb 3f f0 00 00 00 00 00 00 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 7", 0},
    {"a2 c0 80", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_INVALID_UTF8 0", 0},
    {"a3 ed a0 80", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_INVALID_UTF8 0", 0},
    {"a4 f4 90 80 80", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_INVALID_UTF8 0", 0},
    {"c0 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRAILING 1", 0},
    {"81 82 01 c0 01 c0 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 4", 0},
    /* The modes and the duplicate-key option on the same inputs. */
    {"c0 c0", ZMP_MODE_SEQ, 0, D, I, "ok 2 2", 0},
    {"c0 c0", ZMP_MODE_PREFIX, 0, D, I, "ok 1 1", 0},
    {"c0 c0", ZMP_MODE_STREAM, 0, D, I, "ok 2 2", 0},
    {"92 01", ZMP_MODE_STREAM, 0, D, I, "ok 0 0", 0},
    {"92 01", ZMP_MODE_SEQ, 0, D, I, "ZMP_ERR_TRUNCATED 0", 0},
    {"c0 92 01", ZMP_MODE_STREAM, 0, D, I, "ok 1 1", 0},
    {"82 01 c0 01 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 3", 0},
    {"82 01 c0 01 c0", ZMP_MODE_ONE, 1, D, I, "ok 1 5", 0},
    {"83 01 c0 cc 01 c0 cd 00 01 c0", ZMP_MODE_ONE, 1, D, I, "ok 1 10", 0},
    {"82 01 c0 01 c0", ZMP_MODE_SEQ, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 3", 0},
    {"a2 c0 80", ZMP_MODE_ONE, 1, D, I, "ZMP_ERR_INVALID_UTF8 0", 0},
    /* Each limit one under, at and over its boundary. An array of three
     * is four items; a depth of four is four arrays. */
    {"93 01 02 03", ZMP_MODE_ONE, 0, D, 3, "ZMP_ERR_ITEM_LIMIT 3", 0},
    {"93 01 02 03", ZMP_MODE_ONE, 0, D, 4, "ok 1 4", 0},
    {"93 01 02 03", ZMP_MODE_ONE, 0, D, 5, "ok 1 4", 0},
    {"91 91 91 c0", ZMP_MODE_ONE, 0, 4, I, "ok 1 4", 0},
    {"91 91 91 91 c0", ZMP_MODE_ONE, 0, 4, I, "ok 1 5", 0},
    {"91 91 91 91 91 c0", ZMP_MODE_ONE, 0, 4, I, "ZMP_ERR_DEPTH_LIMIT 4", 0},
    {"91 d4 05 00", ZMP_MODE_ONE, 0, 1, I, "ZMP_ERR_DEPTH_LIMIT 1", 0},
    {"91 d4 05 00", ZMP_MODE_ONE, 0, 2, I, "ok 1 4", 0},
    {"d4 05 00", ZMP_MODE_ONE, 0, 1, I, "ok 1 3", 0},
    /* The rest of tools/msgpack/run-mutation-check's guard cases. */
    {"db ff ff ff ff 61", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 0", 0},
    {"93 01 02 03", ZMP_MODE_STREAM, 0, D, I, "ZMP_ERR_SIZE_LIMIT 0", 3},

    /* Duplicate keys of every kind but nil, compared by value; keys of
     * different kinds, or ext types, distinct however alike their bytes
     * (test-duplicate-keys.R). */
    {"82 a1 61 c0 a1 61 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 4", 0},
    {"82 c4 01 61 c0 c4 01 61 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 5", 0},
    {"82 d4 05 61 c0 d4 05 61 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 5", 0},
    {"82 c3 c0 c3 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 3", 0},
    {"82 91 01 c0 91 01 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 4", 0},
    {"82 c3 c0 c2 c0", ZMP_MODE_ONE, 0, D, I, "ok 1 5", 0},
    {"82 a1 61 c0 c4 01 61 c0", ZMP_MODE_ONE, 0, D, I, "ok 1 8", 0},
    {"82 c4 01 61 c0 d4 05 61 c0", ZMP_MODE_ONE, 0, D, I, "ok 1 9", 0},
    {"82 d4 05 61 c0 d4 06 61 c0", ZMP_MODE_ONE, 0, D, I, "ok 1 9", 0},
    {"82 a1 61 c0 a2 61 62 c0", ZMP_MODE_ONE, 0, D, I, "ok 1 8", 0},
    {"82 91 01 c0 91 02 c0", ZMP_MODE_ONE, 0, D, I, "ok 1 7", 0},
    /* Sorting finds a duplicate the input does not put next to its twin:
     * {1, 2, 1}; and "a", "ab", "a" with the bytes after each "a" on
     * either side of "b", which a comparison reading past the shorter key
     * would order inconsistently. */
    {"83 01 c0 02 c0 01 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 5", 0},
    {"83 a1 61 30 a2 61 62 01 a1 61 63", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 8", 0},
    /* The inner map's keys are gone once it closes: the outer "b" is not
     * a duplicate of the inner one. */
    {"82 01 82 a1 61 c0 a1 62 c0 a1 62 c0", ZMP_MODE_ONE, 0, D, I, "ok 1 12", 0},
    /* An inner map whose second key sorts first, below the outer map's key
     * before it: the inner sort stays inside the inner keys, and the outer
     * duplicate is found. */
    {"82 05 82 03 c0 01 c0 05 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 7", 0},
    /* A map after an array nested four deep, inside an array: its keys are
     * still recorded. */
    {"92 91 91 91 c0 82 01 c0 01 c0", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_DUPLICATE_KEY 8", 0},

    /* Truncation found where it is: a map's count against two bytes a
     * pair, and a fixed-size scalar cut short as an array's last element,
     * in the scalar run (test-limits.R). */
    {"81 01", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 0", 0},
    {"91 cd 01", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 1", 0},
    {"92 01 cb 00 00", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 2", 0},
    {"92 a1 61", ZMP_MODE_ONE, 0, D, I, "ZMP_ERR_TRUNCATED 3", 0},

    /* max_items inside a scalar run: the fault names the element that
     * crossed it, mid-run, for one-byte and nine-byte scalars; a run that
     * ends at the limit does not read past its array (#41). */
    {"93 01 02 03", ZMP_MODE_ONE, 0, D, 2, "ZMP_ERR_ITEM_LIMIT 2", 0},
    {"93 cb 00 00 00 00 00 00 00 00 cb 00 00 00 00 00 00 00 00 cb 00 00 00 00 00 00 00 00",
     ZMP_MODE_ONE, 0, D, 2, "ZMP_ERR_ITEM_LIMIT 10", 0},
    {"93 cb 00 00 00 00 00 00 00 00 cb 00 00 00 00 00 00 00 00 cb 00 00 00 00 00 00 00 00",
     ZMP_MODE_ONE, 0, D, 4, "ok 1 28", 0},
    {"92 01 02 03", ZMP_MODE_PREFIX, 0, D, 3, "ok 1 3", 0},
    {"92 01 02 03", ZMP_MODE_STREAM, 0, D, 3, "ok 2 4", 0},
    /* max_items is per object in a stream, and across a sequence. */
    {"01 01 01", ZMP_MODE_SEQ, 0, D, 2, "ZMP_ERR_ITEM_LIMIT 2", 0},
    {"01 01 01", ZMP_MODE_STREAM, 0, D, 1, "ok 3 3", 0},
    {"93 01 02 03 93 01 02 03", ZMP_MODE_STREAM, 0, D, 4, "ok 2 8", 0},
    {"93 01 02 03 93 01 02 03", ZMP_MODE_STREAM, 0, D, 3, "ZMP_ERR_ITEM_LIMIT 3", 0},

    /* max_size per object in a stream: an object of four bytes at three,
     * four and five; what is pending held to it too; a fault inside the
     * first max_size bytes is that fault, and one past them is the size
     * (#35, test-stream.R). */
    {"c0 93 01 02 03", ZMP_MODE_STREAM, 0, D, I, "ZMP_ERR_SIZE_LIMIT 1", 3},
    {"c0 93 01 02 03", ZMP_MODE_STREAM, 0, D, I, "ok 2 5", 4},
    {"c0 93 01 02 03", ZMP_MODE_STREAM, 0, D, I, "ok 2 5", 5},
    {"c0 93 01 02", ZMP_MODE_STREAM, 0, D, I, "ZMP_ERR_SIZE_LIMIT 1", 2},
    {"c0 93 01 02", ZMP_MODE_STREAM, 0, D, I, "ok 1 1", 3},
    {"c0 93 01 02", ZMP_MODE_STREAM, 0, D, I, "ok 1 1", 4},
    {"c0 c0 c0 92 01", ZMP_MODE_STREAM, 0, D, I, "ok 3 3", 3},
    {"db ff ff ff ff 61 61 61", ZMP_MODE_STREAM, 0, D, I, "ZMP_ERR_SIZE_LIMIT 0", 4},
    {"c0 91 c1 00 00 00", ZMP_MODE_STREAM, 0, D, I, "ZMP_ERR_RESERVED 2", 3},
    {"c0 93 01 02 c1", ZMP_MODE_STREAM, 0, D, I, "ZMP_ERR_SIZE_LIMIT 1", 3},
    {"c0 c0 c0 c1 00 00", ZMP_MODE_STREAM, 0, D, I, "ZMP_ERR_RESERVED 3", 2},
};

static void check_cases(void)
{
    for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++) {
        const hostile_case *c = &cases[i];
        size_t n = from_hex(c->hex, buf, sizeof buf);
        const char *got = check_text(buf, n, c->mode, c->dup, c->depth, c->items,
                                     c->size ? c->size : SIZE_MAX, 0);
        EXPECT(strcmp(got, c->want) == 0, "case %zu (%s, mode %d, dup %d, depth %d, items %llu, size %zu): %s, not %s",
               i + 1, c->hex, c->mode, c->dup, c->depth, (unsigned long long) c->items, c->size,
               got, c->want);
    }
}

/* The three generated hostile inputs: 0x91 nested 10^6 deep, 2,000 nested
 * maps, and a map of 20,000 distinct uint 16 keys (40,001 items). */
static void check_generated(void)
{
    size_t n = 1000001;
    uint8_t *d = malloc(n > 80003 ? n : 80003);
    if (!d)
        exit(2);
    memset(d, 0x91, n - 1);
    d[n - 1] = 0xc0;
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 0, D, I), "ZMP_ERR_DEPTH_LIMIT 256") == 0,
           "nested arrays: %s", answer(d, n, ZMP_MODE_ONE, 0, D, I));
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 1, ZMP_MAX_DEPTH_CAP, UINT64_MAX), "ZMP_ERR_DEPTH_LIMIT 1023") == 0,
           "nested arrays at the cap: %s", answer(d, n, ZMP_MODE_ONE, 1, ZMP_MAX_DEPTH_CAP, UINT64_MAX));

    n = 4001;
    memset(d, 0x81, 2000);
    memset(d + 2000, 0xc0, 2001);
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 0, D, I), "ZMP_ERR_DEPTH_LIMIT 256") == 0,
           "nested maps: %s", answer(d, n, ZMP_MODE_ONE, 0, D, I));

    unsigned k = 20000;
    d[0] = 0xde;
    d[1] = (uint8_t) (k / 256);
    d[2] = (uint8_t) (k % 256);
    for (unsigned i = 0; i < k; i++) {
        d[3 + 4 * i] = 0xcd;
        d[4 + 4 * i] = (uint8_t) (i / 256);
        d[5 + 4 * i] = (uint8_t) (i % 256);
        d[6 + 4 * i] = 0xc0;
    }
    n = 3 + 4 * (size_t) k;
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 0, D, I), "ok 1 80003") == 0,
           "a map of 20,000 keys: %s", answer(d, n, ZMP_MODE_ONE, 0, D, I));
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 0, D, 40001), "ok 1 80003") == 0,
           "a map of 20,000 keys at max_items: %s", answer(d, n, ZMP_MODE_ONE, 0, D, 40001));
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 0, D, 40000), "ZMP_ERR_ITEM_LIMIT 80002") == 0,
           "a map of 20,000 keys over max_items: %s", answer(d, n, ZMP_MODE_ONE, 0, D, 40000));
    /* The last key repeats the first: a duplicate at the last pair. */
    d[4 + 4 * (k - 1)] = 0;
    d[5 + 4 * (k - 1)] = 0;
    EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 0, D, I), "ZMP_ERR_DUPLICATE_KEY 79999") == 0,
           "a repeated last key: %s", answer(d, n, ZMP_MODE_ONE, 0, D, I));
    free(d);
}

/* Maps of more than 16 keys, which the merge sort orders: a map16 head
 * and its keys as fixints, each with a nil value. */
static size_t int_map(uint8_t *d, const unsigned *keys, size_t n)
{
    d[0] = 0xde;
    d[1] = (uint8_t) (n >> 8);
    d[2] = (uint8_t) n;
    for (size_t i = 0; i < n; i++) {
        d[3 + 2 * i] = (uint8_t) keys[i];
        d[4 + 2 * i] = 0xc0;
    }
    return 3 + 2 * n;
}

static void check_sorted_maps(void)
{
    unsigned k[64];
    size_t n;
    char want[64];

    /* 0 to 15, then 2 again: the duplicate is at the last key, offset 35,
     * and its twin among the first sixteen. */
    for (unsigned i = 0; i < 16; i++)
        k[i] = i;
    k[16] = 2;
    n = int_map(buf, k, 17);
    EXPECT(strcmp(answer(buf, n, ZMP_MODE_ONE, 0, D, I), "ZMP_ERR_DUPLICATE_KEY 35") == 0,
           "17 ascending keys and a repeat: %s", answer(buf, n, ZMP_MODE_ONE, 0, D, I));
    k[16] = 16;
    n = int_map(buf, k, 17);
    EXPECT(strcmp(answer(buf, n, ZMP_MODE_ONE, 0, D, I), "ok 1 37") == 0,
           "17 ascending keys: %s", answer(buf, n, ZMP_MODE_ONE, 0, D, I));

    /* 0 to 15, then 2 twice more: of three equal keys the second is the
     * duplicate, which a stable sort keeps next to the first. */
    k[16] = 2;
    k[17] = 2;
    n = int_map(buf, k, 18);
    EXPECT(strcmp(answer(buf, n, ZMP_MODE_ONE, 0, D, I), "ZMP_ERR_DUPLICATE_KEY 35") == 0,
           "18 keys, one three times: %s", answer(buf, n, ZMP_MODE_ONE, 0, D, I));

    /* 40 down to 1, then 17 again: every merge takes the right run first. */
    for (unsigned i = 0; i < 40; i++)
        k[i] = 40 - i;
    k[40] = 17;
    n = int_map(buf, k, 41);
    snprintf(want, sizeof want, "ZMP_ERR_DUPLICATE_KEY %d", 3 + 2 * 40);
    EXPECT(strcmp(answer(buf, n, ZMP_MODE_ONE, 0, D, I), want) == 0,
           "41 descending keys and a repeat: %s", answer(buf, n, ZMP_MODE_ONE, 0, D, I));
    k[40] = 41;
    n = int_map(buf, k, 41);
    EXPECT(strcmp(answer(buf, n, ZMP_MODE_ONE, 0, D, I), "ok 1 85") == 0,
           "41 descending keys: %s", answer(buf, n, ZMP_MODE_ONE, 0, D, I));

    /* Two such maps in an array, the second larger, so the sort's buffer
     * grows; the duplicate is in the second, in the middle of its keys. */
    size_t m = 0;
    buf[m++] = 0x92;
    for (unsigned i = 0; i < 17; i++)
        k[i] = i;
    m += int_map(buf + m, k, 17);
    for (unsigned i = 0; i < 30; i++)
        k[i] = 100 - 3 * i;
    k[15] = 100;              /* the first key again, at index 15 */
    size_t second = m;
    m += int_map(buf + m, k, 30);
    snprintf(want, sizeof want, "ZMP_ERR_DUPLICATE_KEY %zu", second + 3 + 2 * 15);
    EXPECT(strcmp(answer(buf, m, ZMP_MODE_ONE, 0, D, I), want) == 0,
           "a map of 17 then one of 30 with a repeat: %s, not %s",
           answer(buf, m, ZMP_MODE_ONE, 0, D, I), want);
}

/* max_items across the scalar run's blocks of 65,536: an array 32 of
 * 70,000 fixints is 70,001 objects, its k-th element at offset 4 + k
 * (#41, test-limits.R). */
static void check_runs(void)
{
    size_t n = 5 + 70000;
    uint8_t *d = malloc(n);
    if (!d)
        exit(2);
    d[0] = 0xdd;
    d[1] = 0x00;
    d[2] = 0x01;
    d[3] = 0x11;
    d[4] = 0x70;
    memset(d + 5, 0x01, 70000);
    static const struct { uint64_t items; const char *want; } at[] = {
        {70002, "ok 1 70005"},
        {70001, "ok 1 70005"},
        {70000, "ZMP_ERR_ITEM_LIMIT 70004"},
        {66000, "ZMP_ERR_ITEM_LIMIT 66004"},
        {65538, "ZMP_ERR_ITEM_LIMIT 65542"},
        {65537, "ZMP_ERR_ITEM_LIMIT 65541"},
        {65536, "ZMP_ERR_ITEM_LIMIT 65540"},
        {65535, "ZMP_ERR_ITEM_LIMIT 65539"},
    };
    for (size_t i = 0; i < sizeof at / sizeof at[0]; i++) {
        EXPECT(strcmp(answer(d, n, ZMP_MODE_ONE, 0, D, at[i].items), at[i].want) == 0,
               "70,000 fixints at max_items %llu: %s, not %s", (unsigned long long) at[i].items,
               answer(d, n, ZMP_MODE_ONE, 0, D, at[i].items), at[i].want);
    }
    free(d);
}

/* The plan: every container's element count, in preorder, maps in pairs. */
static void check_plans(void)
{
    static const struct { const char *hex; const char *want; } at[] = {
        {"93 a1 61 92 01 02 80", "ok 1 7: 3 2 0"},
        {"82 a1 61 91 c0 a1 62 c0", "ok 1 8: 2 1"},
        {"92 81 01 92 c0 c0 90", "ok 1 7: 2 1 2 0"},
        {"dc 00 03 01 cb 00 00 00 00 00 00 00 00 a0", "ok 1 14: 3"},
    };
    for (size_t i = 0; i < sizeof at / sizeof at[0]; i++) {
        size_t n = from_hex(at[i].hex, buf, sizeof buf);
        const char *got = check_text(buf, n, ZMP_MODE_ONE, 0, D, I, SIZE_MAX, 1);
        EXPECT(strcmp(got, at[i].want) == 0, "plan of %s: %s, not %s", at[i].hex, got,
               at[i].want);
    }
}

int main(int argc, char **argv)
{
    const char *suite = argc > 1 ? argv[1] : "tests/testthat/fixtures/msgpack/msgpack-test-suite.tsv";
    const char *python = argc > 2 ? argv[2] : "tests/testthat/fixtures/msgpack/python-msgpack.tsv";
    check_statuses();
    int s = check_file(suite, 0);
    int p = check_file(python, 1);
    EXPECT(s > 200, "only %d suite rows", s);
    EXPECT(p > 80, "only %d Python rows", p);
    check_cases();
    check_generated();
    check_sorted_maps();
    check_runs();
    check_plans();
    if (failures) {
        fprintf(stderr, "mutation_check: %d failure(s)\n", failures);
        return 1;
    }
    printf("mutation_check: %d suite and %d Python rows, %zu cases, the generated inputs: all as known\n",
           s, p, sizeof cases / sizeof cases[0]);
    return 0;
}
