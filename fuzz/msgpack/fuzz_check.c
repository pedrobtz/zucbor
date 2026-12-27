/* libFuzzer target over the R-free check phase (roadmap Stage 7), with
 * zucbor's invariants rather than "no crash" alone:
 *
 *   - relaxing an option never rejects what the stricter one accepted;
 *   - an input that passes as one object passes as a prefix consuming every
 *     byte, and as a sequence and a stream of one object;
 *   - a prefix consuming n bytes passes as one object over those n;
 *   - a stream stops on an object boundary: what it consumed passes as a
 *     sequence, and an input that passes as a sequence is consumed whole;
 *   - every proper prefix of an object that passes is truncation;
 *   - a pass never reports more containers than there are input bytes;
 *   - every fault's status is one zmp_status.c lists, which is the list R
 *     maps to condition classes;
 *   - a stream holding each object to max_size (#35) passes only where it
 *     passes without the limit, consuming the same, with at most max_size
 *     bytes pending; refuses for size only an object with more than
 *     max_size bytes left, after objects that pass on their own, whose
 *     first max_size bytes end inside it; and otherwise fails as it does
 *     without the limit;
 *   - max_items is monotone in every mode (#90): an input passing with no
 *     item limit has a least limit k at which it passes, it is refused at
 *     k - 1 for items and nothing else, and a limit drawn from the input
 *     passes exactly when it is k or more; and that least limit is, for a
 *     sequence, the sum of its objects' and, for a stream, where the
 *     count starts again at each object, the largest of them.
 *
 * Every check of part of the input is of a copy in a malloc() of exactly
 * that part's size, so ASan sees a read past its end (#78).
 *
 * An invariant that fails aborts, which libFuzzer reports as a crash. */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "zmp_check.h"

void zmp_arena_reset(void);

#define REQUIRE(c) do { if (!(c)) abort(); } while (0)

static int listed(const char *status)
{
    for (size_t i = 0; i < zmp_status_count(); i++)
        if (strcmp(zmp_status_at(i), status) == 0)
            return 1;
    return 0;
}

static int check_sized(const uint8_t *d, size_t n, int mode, int dup, int depth,
                       uint64_t items, size_t max_size, zmp_plan *plan, zmp_fault *fault)
{
    zmp_check_opts o;
    o.mode = mode;
    o.duplicate_keys = dup;
    o.max_depth = depth;
    o.max_items = items;
    o.max_size = max_size;
    zmp_plan scratch_plan;
    int r = zmp_check(d, n, &o, plan ? plan : &scratch_plan, fault);
    REQUIRE(r == 0 || (fault->status && listed(fault->status)));
    return r;
}

static int check(const uint8_t *d, size_t n, int mode, int dup, int depth,
                 uint64_t items, zmp_plan *plan, zmp_fault *fault)
{
    return check_sized(d, n, mode, dup, depth, items, SIZE_MAX, plan, fault);
}

/* A copy of d[0, n) in a malloc() of exactly n bytes, freed by the caller. */
static uint8_t *exact(const uint8_t *d, size_t n)
{
    uint8_t *c = malloc(n ? n : 1);
    REQUIRE(c);
    if (n)
        memcpy(c, d, n);
    return c;
}

/* check_sized() of d[0, n), a part of a larger input, in an exact copy. */
static int check_part(const uint8_t *d, size_t n, int mode, int dup, int depth,
                      uint64_t items, size_t max_size, zmp_plan *plan, zmp_fault *fault)
{
    uint8_t *c = exact(d, n);
    int r = check_sized(c, n, mode, dup, depth, items, max_size, plan, fault);
    free(c);
    return r;
}

/* Passes d[0, n) in mode at max_items = items; a refusal is for items. */
static int passes_at(const uint8_t *d, size_t n, int mode, uint64_t items)
{
    zmp_fault fault;
    int r = check(d, n, mode, 0, 64, items, NULL, &fault);
    REQUIRE(r == 0 || strcmp(fault.status, ZMP_ERR_ITEM_LIMIT) == 0);
    zmp_arena_reset();
    return r == 0;
}

/* The least max_items at which d[0, n), which passes in mode with none,
 * passes: every object is at least a byte, so it is at most n. Found by
 * bisection, then held to its definition at k and k - 1. */
static uint64_t least_items(const uint8_t *d, size_t n, int mode)
{
    uint64_t lo = 0, hi = n;
    REQUIRE(passes_at(d, n, mode, hi));
    while (lo < hi) {
        uint64_t mid = lo + (hi - lo) / 2;
        if (passes_at(d, n, mode, mid))
            hi = mid;
        else
            lo = mid + 1;
    }
    REQUIRE(passes_at(d, n, mode, lo));
    REQUIRE(lo == 0 || !passes_at(d, n, mode, lo - 1));
    return lo;
}

/* The max_items invariants (#90), over d[0, n), which passes in mode with
 * no item limit. A limit drawn from the input, below and above k, passes
 * exactly when it is k or more. */
static uint64_t items_monotone(const uint8_t *d, size_t n, int mode)
{
    uint64_t k = least_items(d, n, mode);
    uint64_t draw = n ? (uint64_t) d[n - 1] | ((uint64_t) d[n / 2] << 8) : 0;
    uint64_t below = k ? draw % k : 0, above = k + draw % 1024;
    if (k)
        REQUIRE(!passes_at(d, n, mode, below));
    REQUIRE(passes_at(d, n, mode, above));
    REQUIRE(passes_at(d, n, mode, UINT64_MAX));
    return k;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    zmp_plan plan;
    zmp_fault fault;

    int strict = check(data, size, ZMP_MODE_ONE, 0, 64, 10000, &plan, &fault);
    if (strict == 0) {
        REQUIRE(plan.n_items == 1 && plan.consumed == size);
        REQUIRE(plan.n <= size);
        REQUIRE(check(data, size, ZMP_MODE_ONE, 1, ZMP_MAX_DEPTH_CAP, UINT64_MAX, NULL, &fault) == 0);
        REQUIRE(check(data, size, ZMP_MODE_PREFIX, 0, 64, 10000, &plan, &fault) == 0);
        REQUIRE(plan.consumed == size);
        REQUIRE(check(data, size, ZMP_MODE_SEQ, 0, 64, 10000, &plan, &fault) == 0);
        REQUIRE(plan.n_items == 1);
        REQUIRE(check(data, size, ZMP_MODE_STREAM, 0, 64, 10000, &plan, &fault) == 0);
        REQUIRE(plan.n_items == 1 && plan.consumed == size);
        /* Every proper prefix is truncation, nothing else. Bounded, so a
         * large input does not make one execution quadratic. */
        size_t step = size > 64 ? size / 64 : 1;
        for (size_t k = 0; k < size; k += step) {
            REQUIRE(check_part(data, k, ZMP_MODE_ONE, 0, 64, 10000, SIZE_MAX, NULL, &fault) == 1);
            REQUIRE(strcmp(fault.status, ZMP_ERR_TRUNCATED) == 0);
        }
    }
    zmp_arena_reset();

    if (check(data, size, ZMP_MODE_PREFIX, 0, 64, 10000, &plan, &fault) == 0) {
        size_t used = plan.consumed;
        REQUIRE(used >= 1 && used <= size);
        REQUIRE(check_part(data, used, ZMP_MODE_ONE, 0, 64, 10000, SIZE_MAX, NULL, &fault) == 0);
    }
    zmp_arena_reset();

    if (check(data, size, ZMP_MODE_SEQ, 0, 64, 10000, &plan, &fault) == 0) {
        size_t items = plan.n_items;
        REQUIRE(check(data, size, ZMP_MODE_SEQ, 1, ZMP_MAX_DEPTH_CAP, UINT64_MAX, NULL, &fault) == 0);
        REQUIRE(check(data, size, ZMP_MODE_STREAM, 0, 64, 10000, &plan, &fault) == 0);
        REQUIRE(plan.consumed == size && plan.n_items == items);
    }
    zmp_arena_reset();

    if (check(data, size, ZMP_MODE_STREAM, 0, 64, 10000, &plan, &fault) == 0) {
        size_t used = plan.consumed;
        REQUIRE(used <= size);
        REQUIRE(check_part(data, used, ZMP_MODE_SEQ, 0, 64, UINT64_MAX, SIZE_MAX, NULL, &fault) == 0);
    }
    zmp_arena_reset();

    /* A stream's max_size per object, from 1 to 64 bytes by the first byte. */
    size_t cap = 1 + (size ? data[0] % 64u : 0);
    if (check_sized(data, size, ZMP_MODE_STREAM, 0, 64, 10000, cap, &plan, &fault) == 0) {
        size_t used = plan.consumed, items = plan.n_items;
        REQUIRE(used <= size && size - used <= cap);
        REQUIRE(check(data, size, ZMP_MODE_STREAM, 0, 64, 10000, &plan, &fault) == 0);
        REQUIRE(plan.consumed == used && plan.n_items == items);
    } else if (strcmp(fault.status, ZMP_ERR_SIZE_LIMIT) == 0) {
        size_t at = (size_t) fault.offset;
        REQUIRE(fault.offset >= 0 && at < size && size - at > cap);
        REQUIRE(fault.limit && strcmp(fault.limit, "max_size") == 0);
        REQUIRE(check_part(data, at, ZMP_MODE_STREAM, 0, 64, 10000, SIZE_MAX, &plan, &fault) == 0);
        REQUIRE(plan.consumed == at);
        REQUIRE(check_part(data + at, cap, ZMP_MODE_STREAM, 0, 64, 10000, SIZE_MAX, &plan, &fault) == 0);
        REQUIRE(plan.consumed == 0);
    } else {
        const char *status = fault.status;
        double offset = fault.offset;
        REQUIRE(check(data, size, ZMP_MODE_STREAM, 0, 64, 10000, NULL, &fault) == 1);
        REQUIRE(strcmp(fault.status, status) == 0 && fault.offset == offset);
    }
    zmp_arena_reset();

    /* max_items (#90): monotone as one object, and over the complete
     * objects a stream reads, as a sequence and as a stream, each against
     * its objects' own least limits, which a prefix check splits off. */
    if (check(data, size, ZMP_MODE_ONE, 0, 64, UINT64_MAX, NULL, &fault) == 0) {
        zmp_arena_reset();
        items_monotone(data, size, ZMP_MODE_ONE);
    }
    zmp_arena_reset();
    if (check(data, size, ZMP_MODE_STREAM, 0, 64, UINT64_MAX, &plan, &fault) == 0) {
        size_t used = plan.consumed;
        zmp_arena_reset();
        uint8_t *whole = exact(data, used);
        uint64_t sum = 0, most = 0;
        size_t pos = 0, objects = 0;
        while (pos < used && objects < 64) {
            REQUIRE(check(whole + pos, used - pos, ZMP_MODE_PREFIX, 0, 64, UINT64_MAX,
                          &plan, &fault) == 0);
            size_t len = plan.consumed;
            zmp_arena_reset();
            REQUIRE(len >= 1 && len <= used - pos);
            uint8_t *one = exact(whole + pos, len);
            uint64_t k = items_monotone(one, len, ZMP_MODE_ONE);
            free(one);
            sum += k;
            most = k > most ? k : most;
            pos += len;
            objects++;
        }
        uint64_t seq = items_monotone(whole, used, ZMP_MODE_SEQ);
        uint64_t stream = items_monotone(whole, used, ZMP_MODE_STREAM);
        if (pos == used) {
            REQUIRE(seq == sum);
            REQUIRE(stream == most);
        }
        free(whole);
    }
    zmp_arena_reset();
    return 0;
}
