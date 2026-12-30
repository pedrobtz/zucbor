/* R to MessagePack, deterministically: design sections 7 and 8.
 *
 * One pass into a zubin buffer owned by a finalized external pointer
 * (zb_r_buf_new()), so an error raised from anywhere -- an unsupported type
 * deep in a list, an as_msgpack() method, an interrupt -- frees it (design
 * section 13); the result is one copy into a RAWSXP of exactly the right
 * size, after which the buffer is freed eagerly. A map's non-str keys are
 * each encoded once into a buffer of their own, owned the same way, then
 * merge-sorted by their bytes and checked for duplicates before the map is
 * written (design section 8, rule 4).
 *
 * Every multi-byte field is written big-endian through zubin's puts, byte
 * by byte, so a big-endian host writes the same bytes. */

#include <errno.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#include <zufast/utf8.h>
#include <zubin.h>
#include <zubin-r.h>

#include "zmp.h"
#include "zmp_encode.h"

#include <R_ext/Riconv.h>

typedef struct {
    const uint8_t *key;
    size_t key_len;
    R_xlen_t index;
} zmp_entry;

/* ---- faults ------------------------------------------------------------------ */

void zmp_fail_encode(zmp_encoder *e, const char *status, const char *detail)
{
    zmp_fault f;
    f.status = status;
    f.detail = detail;
    f.offset = NA_REAL;
    f.limit = NULL;
    f.limit_value = NA_REAL;
    if (strcmp(status, ZMP_ERR_DEPTH_LIMIT) == 0) {
        f.limit = "max_depth";
        f.limit_value = e->max_depth;
    }
    zmp_raise(&f, e->call);
}

/* ---- output ------------------------------------------------------------------ */

#define ZMP_INTERRUPT_EVERY 65536u

/* Every 65,536 items anywhere in an encoding -- an element, a list or map
 * entry, a data frame cell, a step of a key sort -- an interrupt or a time
 * limit may end it, as in the check and the build (design section 12,
 * #68). The output and every key buffer are owned by finalized external
 * pointers, and everything else is R_alloc()ed or PROTECTed; no iconv
 * descriptor or other malloc()ed memory is held across a check. */
static void tick(zmp_encoder *e)
{
    if (++e->items % ZMP_INTERRUPT_EVERY == 0)
        R_CheckUserInterrupt();
}

static void check(zmp_encoder *e, zb_status st)
{
    if (st)
        zmp_fail_encode(e, ZMP_ERR_UNREPRESENTABLE, "not enough memory for the encoding");
}

void zmp_put(zmp_encoder *e, const void *p, size_t n)
{
    check(e, zb_put_bytes(e->out, p, n));
}

void zmp_put_byte(zmp_encoder *e, uint8_t b)
{
    check(e, zb_put_u8(e->out, b));
}

/* A head byte followed by a big-endian field of 1, 2, 4 or 8 bytes. */
static void put_head(zmp_encoder *e, uint8_t byte, int width, uint64_t v)
{
    zmp_put_byte(e, byte);
    switch (width) {
    case 1: check(e, zb_put_u8(e->out, (uint8_t) v)); break;
    case 2: check(e, zb_put_u16be(e->out, (uint16_t) v)); break;
    case 4: check(e, zb_put_u32be(e->out, (uint32_t) v)); break;
    case 8: check(e, zb_put_u64be(e->out, v)); break;
    default: break;
    }
}

/* ---- integers (design section 8, rule 1) --------------------------------------- */

/* The smallest form of a non-negative integer: positive fixint, then the
 * unsigned family. */
static void put_uint(zmp_encoder *e, uint64_t v)
{
    if (v <= 0x7f)
        zmp_put_byte(e, (uint8_t) v);
    else if (v <= 0xff)
        put_head(e, 0xcc, 1, v);
    else if (v <= 0xffff)
        put_head(e, 0xcd, 2, v);
    else if (v <= 0xffffffffu)
        put_head(e, 0xce, 4, v);
    else
        put_head(e, 0xcf, 8, v);
}

/* The smallest form of the negative integer -1 - raw (raw < 2^63):
 * negative fixint, then the signed family. */
static void put_negative(zmp_encoder *e, uint64_t raw)
{
    if (raw < 32)
        zmp_put_byte(e, (uint8_t) (0xe0 | (31 - raw)));      /* -1 is 0xff */
    else if (raw < 128)
        put_head(e, 0xd0, 1, (uint64_t) (uint8_t) (0xff - raw));
    else if (raw < 32768)
        put_head(e, 0xd1, 2, (uint64_t) (uint16_t) (0xffff - raw));
    else if (raw < UINT64_C(2147483648))
        put_head(e, 0xd2, 4, (uint64_t) (uint32_t) (0xffffffffu - raw));
    else
        put_head(e, 0xd3, 8, UINT64_MAX - raw);
}

void zmp_put_int(zmp_encoder *e, int negative, uint64_t raw)
{
    if (negative)
        put_negative(e, raw);
    else
        put_uint(e, raw);
}

/* ---- floats (design section 8, rule 2) ------------------------------------------ */

/* float 64 by default; float 32 under floats = "shortest" when it holds d
 * exactly. Every NaN is written as one canonical quiet NaN: R's NaN has a
 * sign bit on x86 and none on ARM, and bytes must not depend on the host.
 * (NA_real_ is not a float: it is nil.) */
static void put_float(zmp_encoder *e, double d)
{
    if (isnan(d)) {
        if (e->floats_shortest)
            put_head(e, 0xca, 4, UINT32_C(0x7fc00000));
        else
            put_head(e, 0xcb, 8, UINT64_C(0x7ff8000000000000));
        return;
    }
    if (e->floats_shortest) {
        float f = (float) d;
        if ((double) f == d) {
            uint32_t u;
            memcpy(&u, &f, 4);
            put_head(e, 0xca, 4, u);
            return;
        }
    }
    uint64_t u;
    memcpy(&u, &d, 8);
    put_head(e, 0xcb, 8, u);
}

/* A double: an integer when it is whole, within -2^63 .. 2^64 - 1 and not
 * -0 (design section 7.1, D6), else a float. */
void zmp_put_double(zmp_encoder *e, double d)
{
    const double two63 = 9223372036854775808.0, two64 = 18446744073709551616.0;
    if (R_FINITE(d) && d == trunc(d) && d >= -two63 && d < two64 && !(d == 0 && signbit(d))) {
        if (d >= 0)
            put_uint(e, (uint64_t) d);
        else
            put_negative(e, (uint64_t) (-d) - 1);   /* -d <= 2^63 */
        return;
    }
    put_float(e, d);
}

/* ---- str, bin ------------------------------------------------------------------ */

static void put_str_head(zmp_encoder *e, size_t n)
{
    if (n <= 31)
        zmp_put_byte(e, (uint8_t) (0xa0 | n));
    else if (n <= 0xff)
        put_head(e, 0xd9, 1, n);
    else if (n <= 0xffff)
        put_head(e, 0xda, 2, n);
    else if ((uint64_t) n <= 0xffffffffu)
        put_head(e, 0xdb, 4, n);
    else
        zmp_fail_encode(e, ZMP_ERR_UNREPRESENTABLE, "a string longer than MessagePack's 2^32 - 1 bytes");
}

/* Windows-1252's 0x80 .. 0x9f as Unicode code points, 0 for the five bytes
 * it leaves unassigned; 0xa0 .. 0xff are U+00A0 .. U+00FF, as in Latin-1.
 * R translates a latin1-marked string as Windows-1252 (?Encoding), and so
 * does the encoder, from this table rather than iconv(), whose platforms
 * disagree on the unassigned bytes. */
static const uint16_t cp1252_high[32] = {
    0x20ac, 0, 0x201a, 0x0192, 0x201e, 0x2026, 0x2020, 0x2021,
    0x02c6, 0x2030, 0x0160, 0x2039, 0x0152, 0, 0x017d, 0,
    0, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014,
    0x02dc, 0x2122, 0x0161, 0x203a, 0x0153, 0, 0x017e, 0x0178
};

static int is_ascii(const char *p, size_t n)
{
    for (size_t i = 0; i < n; i++)
        if ((unsigned char) p[i] >= 0x80)
            return 0;
    return 1;
}

/* A latin1-marked string's n bytes as UTF-8, at most 3 bytes for each. */
static const char *from_cp1252(zmp_encoder *e, const char *p, size_t n, size_t *len)
{
    uint8_t *out = (uint8_t *) R_alloc(n + 1, 3);
    size_t k = 0;
    for (size_t i = 0; i < n; i++) {
        unsigned c = (unsigned char) p[i];
        if (c >= 0x80 && c < 0xa0) {
            c = cp1252_high[c - 0x80];
            if (c == 0)
                zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE,
                                "a latin1 string holds a byte Windows-1252, as R reads latin1, "
                                "has no character for");
        }
        if (c < 0x80) {
            out[k++] = (uint8_t) c;
        } else if (c < 0x800) {
            out[k++] = (uint8_t) (0xc0 | (c >> 6));
            out[k++] = (uint8_t) (0x80 | (c & 0x3f));
        } else {
            out[k++] = (uint8_t) (0xe0 | (c >> 12));
            out[k++] = (uint8_t) (0x80 | ((c >> 6) & 0x3f));
            out[k++] = (uint8_t) (0x80 | (c & 0x3f));
        }
    }
    *len = k;
    return (const char *) out;
}

/* An unmarked string in a session whose native encoding is not UTF-8, as
 * UTF-8 through Riconv, refused on any failure: an invalid or incomplete
 * sequence, or a conversion iconv reports as not reversible. The
 * descriptor is opened after the output buffer is allocated and closed
 * before any R call, so no longjmp can leak it; a buffer that proves too
 * small is replaced by one twice the size and the conversion started
 * again. */
static const char *from_native(zmp_encoder *e, const char *p, size_t n, size_t *len)
{
    const char *bad = "a string cannot be translated exactly from the session's encoding to UTF-8";
    /* Room for four bytes of UTF-8 for each byte in, at first. R_alloc()
     * refuses a size that overflows, before the descriptor is open. */
    size_t units = n + 4;
    for (;;) {
        char *out = R_alloc(units, 4);
        size_t cap = units * 4;
        void *cd = Riconv_open("UTF-8", "");
        /* No test reaches this: every platform R runs on converts its
         * locales' encodings to UTF-8, and R's own translation would fail
         * the same way. */
        if (cd == (void *) -1)
            zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, bad);
        const char *in = p;
        size_t in_left = n, out_left = cap;
        char *o = out;
        int err = 0;
        size_t r = Riconv(cd, &in, &in_left, &o, &out_left);
        if (r == (size_t) -1)
            err = errno;
        else if (Riconv(cd, NULL, NULL, &o, &out_left) == (size_t) -1)
            err = errno;    /* the shift sequence that ends a stateful encoding */
        Riconv_close(cd);
        /* A buffer too small: unreached in practice, as no encoding R
         * supports needs more than four bytes of UTF-8 for one byte in. */
        if (err == E2BIG && units <= SIZE_MAX / 2) {
            units *= 2;
            continue;
        }
        if (err || r != 0)
            zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, bad);
        *len = cap - out_left;
        return out;
    }
}

/* A CHARSXP as UTF-8 bytes, exactly, or refused as invalid_argument: never
 * an escape such as <xx>, which Rf_translateCharUTF8() writes for a byte it
 * cannot translate, so that the bytes depended on the session (#55).
 * ASCII is written as it is; a UTF-8-marked string, and an unmarked one in
 * a UTF-8 session, are validated; a latin1-marked one is translated as R
 * reads latin1, as Windows-1252; an unmarked one in any other session is
 * translated from the session's encoding; a "bytes" one has no text.
 * Names, factor levels and values all come here. May allocate in
 * R_alloc(); the caller restores vmax when done with the bytes. */
static const char *utf8_of(zmp_encoder *e, SEXP s, size_t *n)
{
    cetype_t ce = Rf_getCharCE(s);
    const char *p = CHAR(s);
    size_t len = (size_t) LENGTH(s);
    if (ce == CE_BYTES)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "a string marked as \"bytes\" has no text encoding");
    if (is_ascii(p, len)) {
        *n = len;
        return p;
    }
    if (ce == CE_LATIN1)
        return from_cp1252(e, p, len, n);
    if (ce != CE_UTF8 && !e->native_utf8)
        p = from_native(e, p, len, &len);
    if (!zuf_utf8_valid(p, len))
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "a string is not valid UTF-8");
    *n = len;
    return p;
}

void zmp_put_str(zmp_encoder *e, SEXP s)
{
    const void *vmax = vmaxget();
    size_t n;
    const char *u = utf8_of(e, s, &n);
    put_str_head(e, n);
    zmp_put(e, u, n);
    vmaxset(vmax);
}

static void put_bin(zmp_encoder *e, const uint8_t *p, size_t n)
{
    if (n <= 0xff)
        put_head(e, 0xc4, 1, n);
    else if (n <= 0xffff)
        put_head(e, 0xc5, 2, n);
    else if ((uint64_t) n <= 0xffffffffu)
        put_head(e, 0xc6, 4, n);
    else
        zmp_fail_encode(e, ZMP_ERR_UNREPRESENTABLE, "a raw vector longer than MessagePack's 2^32 - 1 bytes");
    zmp_put(e, p, n);
}

/* ---- ext ----------------------------------------------------------------------- */

/* fixext for payloads of 1, 2, 4, 8 and 16 bytes, else the smallest ext 8,
 * 16 or 32. depth is the ext's level: an ext is a level, as the decoder
 * counts it. */
void zmp_put_ext(zmp_encoder *e, int type, const uint8_t *p, size_t n, int depth)
{
    zmp_check_depth(e, depth);
    /* No test reaches this (#82): both callers pass a type in range,
     * zmp_encode_converted() after checking a msgpack_ext's, zmp_put_time()
     * -1. It stays as the type byte's own guard. */
    if (type < -128 || type > 127)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "an ext type is not from -128 to 127");
    uint8_t t = (uint8_t) (type & 0xff);
    switch (n) {
    case 1: zmp_put_byte(e, 0xd4); break;
    case 2: zmp_put_byte(e, 0xd5); break;
    case 4: zmp_put_byte(e, 0xd6); break;
    case 8: zmp_put_byte(e, 0xd7); break;
    case 16: zmp_put_byte(e, 0xd8); break;
    default:
        if (n <= 0xff)
            put_head(e, 0xc7, 1, n);
        else if (n <= 0xffff)
            put_head(e, 0xc8, 2, n);
        else if ((uint64_t) n <= 0xffffffffu)
            put_head(e, 0xc9, 4, n);
        else
            zmp_fail_encode(e, ZMP_ERR_UNREPRESENTABLE, "an ext payload longer than 2^32 - 1 bytes");
    }
    zmp_put_byte(e, t);
    zmp_put(e, p, n);
}

/* ---- msgpack_bigint ---------------------------------------------------------- */

/* A canonical decimal (checked by the constructor, and again here) within
 * -2^63 .. 2^64 - 1, as its smallest integer form; beyond, there is no
 * MessagePack integer to write (design section 7.1). */
static void put_bigint(zmp_encoder *e, SEXP s)
{
    if (s == NA_STRING) {
        zmp_put_byte(e, 0xc0);
        return;
    }
    const char *p = CHAR(s);
    int negative = *p == '-';
    p += negative;
    size_t n = strlen(p);
    if (n == 0 || (n > 1 && p[0] == '0'))
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "a msgpack_bigint is not a canonical decimal integer");
    uint64_t v = 0;
    int over = 0;
    for (size_t i = 0; i < n; i++) {
        if (p[i] < '0' || p[i] > '9')
            zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "a msgpack_bigint is not a canonical decimal integer");
        unsigned d = (unsigned) (p[i] - '0');
        if (v > (UINT64_MAX - d) / 10)
            over = 1;
        else
            v = v * 10 + d;
    }
    if (negative && v == 0)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "a msgpack_bigint is \"-0\"");
    if (over || (negative && v > (UINT64_C(1) << 63)))
        zmp_fail_encode(e, ZMP_ERR_UNREPRESENTABLE,
                        "a msgpack_bigint outside -2^63 .. 2^64 - 1 has no MessagePack form");
    zmp_put_int(e, negative, negative ? v - 1 : v);
}

/* ---- maps ---------------------------------------------------------------------- */

static int entry_cmp(const zmp_entry *a, const zmp_entry *b)
{
    size_t n = a->key_len < b->key_len ? a->key_len : b->key_len;
    int r = n ? memcmp(a->key, b->key, n) : 0;
    if (r)
        return r;
    return a->key_len < b->key_len ? -1 : (a->key_len > b->key_len ? 1 : 0);
}

/* str keys by UTF-8 length, then bytes: the bytewise order of their
 * encodings, since a str head grows with the length (0xa0 + n below 32,
 * then 0xd9 n, 0xda nn, 0xdb nnnn), so no key needs encoding to be sorted. */
static int text_cmp(const zmp_entry *a, const zmp_entry *b)
{
    if (a->key_len != b->key_len)
        return a->key_len < b->key_len ? -1 : 1;
    return a->key_len ? memcmp(a->key, b->key, a->key_len) : 0;
}

/* Merge sort: deterministic, and O(n log n) on any key order. Input already
 * in order is detected in one pass and left alone. */
static void sort_entries(zmp_encoder *e, zmp_entry *a, R_xlen_t n,
                         int (*cmp)(const zmp_entry *, const zmp_entry *))
{
    R_xlen_t run = 1;
    while (run < n && cmp(&a[run - 1], &a[run]) < 0) {
        run++;
        tick(e);
    }
    if (run >= n)
        return;
    zmp_entry *tmp = (zmp_entry *) R_alloc((size_t) n, sizeof(zmp_entry));
    zmp_entry *src = a, *dst = tmp;
    for (R_xlen_t width = 1; width < n; width *= 2) {
        for (R_xlen_t lo = 0; lo < n; lo += 2 * width) {
            R_xlen_t mid = lo + width < n ? lo + width : n;
            R_xlen_t hi = lo + 2 * width < n ? lo + 2 * width : n;
            R_xlen_t i = lo, j = mid, k = lo;
            while (i < mid && j < hi) {
                dst[k++] = cmp(&src[j], &src[i]) < 0 ? src[j++] : src[i++];
                tick(e);
            }
            while (i < mid)
                dst[k++] = src[i++];
            while (j < hi)
                dst[k++] = src[j++];
        }
        zmp_entry *t = src;
        src = dst;
        dst = t;
    }
    if (src != a)
        memcpy(a, src, (size_t) n * sizeof(zmp_entry));
}

/* Encodes one key on its own, once, into a zubin buffer owned by an
 * external pointer, and returns a copy of its bytes in R_alloc() memory. A
 * key may hold a class with an as_msgpack() method, which must run once
 * (zucbor Stage 10). */
static const uint8_t *encode_key(zmp_encoder *e, SEXP key, int depth, size_t *len)
{
    zb_status st;
    SEXP owner = PROTECT(zb_r_buf_new(0, 0, &st));
    if (st)
        zmp_fail_encode(e, ZMP_ERR_UNREPRESENTABLE, "not enough memory for the encoding");
    zmp_encoder sub = *e;
    sub.out = zb_r_buf_get(owner);
    /* A key is encoded unboxed whatever auto_unbox says for values, as a
     * name is always a single str: under auto_unbox = FALSE the key 1L
     * would otherwise be the array [1], and collide with I(1L) (#59). */
    sub.auto_unbox = 1;
    zmp_encode_value(&sub, key, depth);
    e->items = sub.items;
    size_t n = sub.out->len;
    uint8_t *buf = (uint8_t *) R_alloc(n ? n : 1, 1);
    if (n)
        memcpy(buf, sub.out->data, n);
    zb_r_buf_free(owner);
    UNPROTECT(1);
    *len = n;
    return buf;
}

static void put_map_head(zmp_encoder *e, R_xlen_t n)
{
    if (n <= 15)
        zmp_put_byte(e, (uint8_t) (0x80 | n));
    else if (n <= 0xffff)
        put_head(e, 0xde, 2, (uint64_t) n);
    else if ((uint64_t) n <= 0xffffffffu)
        put_head(e, 0xdf, 4, (uint64_t) n);
    else
        zmp_fail_encode(e, ZMP_ERR_UNREPRESENTABLE, "a map with more than 2^32 - 1 entries");
}

void zmp_put_array_head(zmp_encoder *e, R_xlen_t n)
{
    if (n <= 15)
        zmp_put_byte(e, (uint8_t) (0x90 | n));
    else if (n <= 0xffff)
        put_head(e, 0xdc, 2, (uint64_t) n);
    else if ((uint64_t) n <= 0xffffffffu)
        put_head(e, 0xdd, 4, (uint64_t) n);
    else
        zmp_fail_encode(e, ZMP_ERR_UNREPRESENTABLE, "an array with more than 2^32 - 1 elements");
}

/* A map from keys (a list, or R_NilValue with str names) and values, in
 * the bytewise order of the encoded keys, with no duplicates. depth is the
 * map's entries' level. The entry array is R_alloc()ed per map and released
 * with the map's own vmax mark, so no pool outlives the map that made it:
 * zucbor's per-depth pools once let a nested map write into a released
 * block (zucbor Stage 10). */
void zmp_put_map(zmp_encoder *e, SEXP keys, SEXP names, SEXP values, R_xlen_t n, int depth)
{
    const void *vmax = vmaxget();
    zmp_entry *entries = (zmp_entry *) R_alloc((size_t) n + 1, sizeof(zmp_entry));
    int text = keys == R_NilValue;
    for (R_xlen_t i = 0; i < n; i++) {
        if (text)
            entries[i].key = (const uint8_t *) utf8_of(e, STRING_ELT(names, i), &entries[i].key_len);
        else
            entries[i].key = encode_key(e, VECTOR_ELT(keys, i), depth, &entries[i].key_len);
        entries[i].index = i;
        tick(e);
    }
    int (*cmp)(const zmp_entry *, const zmp_entry *) = text ? text_cmp : entry_cmp;
    sort_entries(e, entries, n, cmp);
    for (R_xlen_t i = 1; i < n; i++)
        if (cmp(&entries[i - 1], &entries[i]) == 0)
            zmp_fail_encode(e, ZMP_ERR_DUPLICATE_KEY, "two map keys encode identically");
    put_map_head(e, n);
    for (R_xlen_t i = 0; i < n; i++) {
        if (text)
            put_str_head(e, entries[i].key_len);
        zmp_put(e, entries[i].key, entries[i].key_len);
        if (TYPEOF(values) == VECSXP)
            zmp_encode_value(e, VECTOR_ELT(values, entries[i].index), depth);
        else
            zmp_encode_element(e, values, entries[i].index, depth);
        tick(e);
    }
    vmaxset(vmax);
}

/* Names that can be map keys: present on every element, not NA, not "". */
static int check_names(zmp_encoder *e, SEXP names, R_xlen_t n)
{
    if (names == R_NilValue)
        return 0;
    for (R_xlen_t i = 0; i < n; i++) {
        SEXP s = STRING_ELT(names, i);
        if (s == NA_STRING || CHAR(s)[0] == '\0')
            zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE,
                            "names must be all present and non-empty, or absent");
    }
    return 1;
}

/* ---- vectors ------------------------------------------------------------------- */

/* Rf_inherits(), not OBJECT(): the latter is non-API in current R. */
int zmp_is_class(SEXP x, const char *cls)
{
    return Rf_inherits(x, cls);
}

void zmp_check_depth(zmp_encoder *e, int depth)
{
    if (depth > e->max_depth)
        zmp_fail_encode(e, ZMP_ERR_DEPTH_LIMIT, NULL);
}

/* One element of an atomic vector, or of a classed one. depth is the level
 * an ext would take, for the classes that write one. */
void zmp_encode_element(zmp_encoder *e, SEXP x, R_xlen_t i, int depth)
{
    switch (TYPEOF(x)) {
    case LGLSXP: {
        int v = LOGICAL(x)[i];
        zmp_put_byte(e, v == NA_LOGICAL ? 0xc0 : v ? 0xc3 : 0xc2);
        return;
    }
    case INTSXP: {
        int v = INTEGER(x)[i];
        if (zmp_is_class(x, "POSIXct") || zmp_is_class(x, "Date")) {
            zmp_put_time(e, x, v == NA_INTEGER ? NA_REAL : (double) v, depth);
        } else if (v == NA_INTEGER) {
            zmp_put_byte(e, 0xc0);
        } else if (zmp_is_class(x, "factor")) {
            SEXP levels = Rf_getAttrib(x, R_LevelsSymbol);
            if (TYPEOF(levels) != STRSXP || v < 1 || v > LENGTH(levels))
                zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "a factor code has no level");
            /* An NA level (exclude = NULL, addNA()) is NA, as its label is (#53). */
            SEXP level = STRING_ELT(levels, v - 1);
            if (level == NA_STRING)
                zmp_put_byte(e, 0xc0);
            else
                zmp_put_str(e, level);
        } else {
            zmp_put_int(e, v < 0, v < 0 ? (uint64_t) (-1 - (int64_t) v) : (uint64_t) v);
        }
        return;
    }
    case REALSXP: {
        double v = REAL(x)[i];
        if (zmp_is_class(x, "POSIXct") || zmp_is_class(x, "Date"))
            zmp_put_time(e, x, v, depth);
        else if (ISNA(v))
            zmp_put_byte(e, 0xc0);      /* NA_real_; NaN is a float */
        else
            zmp_put_double(e, v);
        return;
    }
    case STRSXP: {
        SEXP s = STRING_ELT(x, i);
        if (zmp_is_class(x, "msgpack_bigint"))
            put_bigint(e, s);
        else if (s == NA_STRING)
            zmp_put_byte(e, 0xc0);
        else
            zmp_put_str(e, s);
        return;
    }
    default:
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE, "a vector of this type has no MessagePack form");
    }
}

static int unboxed(const zmp_encoder *e, SEXP x)
{
    return e->auto_unbox && XLENGTH(x) == 1 && !zmp_is_class(x, "AsIs");
}

/* depth is the level of the container x would be; a scalar is no level. */
void zmp_encode_value(zmp_encoder *e, SEXP x, int depth)
{
    if (zmp_convert_hook(e, x, depth))
        return;
    zmp_encode_converted(e, x, depth);
}

/* Checks that x, a msgpack_map or msgpack_ext, has its constructor's
 * shape before any element is read: a list of exactly two elements named
 * first and second, in that order, as msgpack_map(), msgpack_ext() and the
 * decoder build it. Anything else is refused rather than read by position
 * (#60). */
static void check_fields(zmp_encoder *e, SEXP x, const char *first, const char *second,
                         const char *detail)
{
    if (TYPEOF(x) != VECSXP || XLENGTH(x) != 2)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, detail);
    SEXP names = PROTECT(Rf_getAttrib(x, R_NamesSymbol));
    if (TYPEOF(names) != STRSXP || XLENGTH(names) != 2 ||
        strcmp(CHAR(STRING_ELT(names, 0)), first) != 0 ||
        strcmp(CHAR(STRING_ELT(names, 1)), second) != 0)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, detail);
    UNPROTECT(1);
}

#define BIGINT_NOT_TEXT "a msgpack_bigint must be character, as msgpack_bigint() makes it"

/* x as it is, with no as_msgpack() call for x itself: an as_msgpack()
 * method's result comes here, so its class is not converted again, though
 * its elements are. */
void zmp_encode_converted(zmp_encoder *e, SEXP x, int depth)
{
    /* An S4 object reaches here only when no as_msgpack() method converted
     * it, or as a method's result. One that extends a basic type has that
     * type underneath, and its slots would be dropped (#61). */
    if (Rf_isS4(x))
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        "S4 objects have no MessagePack form; give the class an as_msgpack() method");
    if (zmp_is_class(x, "msgpack_ext")) {
        check_fields(e, x, "type", "data",
                     "a msgpack_ext must be a list of type and data, as msgpack_ext() makes it");
        SEXP type = VECTOR_ELT(x, 0), data = VECTOR_ELT(x, 1);
        if ((TYPEOF(type) != INTSXP && TYPEOF(type) != REALSXP) || XLENGTH(type) != 1 ||
            TYPEOF(data) != RAWSXP)
            zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE,
                            "a msgpack_ext needs a type from -128 to 127 and raw data");
        double t = Rf_asReal(type);
        if (!(t >= -128 && t <= 127 && t == trunc(t)))
            zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "an ext type is not from -128 to 127");
        if (t == -1 && !zmp_timestamp_ok(RAW(data), (size_t) XLENGTH(data)))
            zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE,
                            "an ext of type -1 is not a valid timestamp payload");
        zmp_put_ext(e, (int) t, RAW(data), (size_t) XLENGTH(data), depth);
        return;
    }
    /* The other classes the encoder writes itself are read by their type:
     * one on another type is not in its constructor's form (#60). */
    if (zmp_is_class(x, "msgpack_bigint") && TYPEOF(x) != STRSXP)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, BIGINT_NOT_TEXT);
    if (zmp_is_class(x, "data.frame") && TYPEOF(x) != VECSXP)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE,
                        "a data frame must be a list of columns, as data.frame() makes it");
    if (zmp_is_class(x, "msgpack_map")) {
        check_fields(e, x, "keys", "values",
                     "a msgpack_map must be a list of keys and values, as msgpack_map() makes it");
        SEXP keys = VECTOR_ELT(x, 0), values = VECTOR_ELT(x, 1);
        if (TYPEOF(keys) != VECSXP || TYPEOF(values) != VECSXP ||
            XLENGTH(keys) != XLENGTH(values))
            zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE,
                            "a msgpack_map needs keys and values lists of equal length");
        zmp_check_depth(e, depth);
        zmp_put_map(e, keys, R_NilValue, values, XLENGTH(keys), depth + 1);
        return;
    }
    switch (TYPEOF(x)) {
    case NILSXP:
        zmp_put_byte(e, 0xc0);
        return;
    case RAWSXP:
        put_bin(e, RAW(x), (size_t) XLENGTH(x));
        return;
    case LGLSXP:
    case INTSXP:
    case REALSXP:
    case STRSXP: {
        if (zmp_is_class(x, "POSIXlt"))
            zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                            "POSIXlt has no MessagePack form; use as.POSIXct()");
        R_xlen_t n = XLENGTH(x);
        /* PROTECTed although reachable through x: rchk cannot see that. */
        SEXP names = PROTECT(Rf_getAttrib(x, R_NamesSymbol));
        if (check_names(e, names, n)) {
            zmp_check_depth(e, depth);
            zmp_put_map(e, R_NilValue, names, x, n, depth + 1);
            UNPROTECT(1);
            return;
        }
        UNPROTECT(1);
        if (unboxed(e, x)) {
            zmp_encode_element(e, x, 0, depth);
            return;
        }
        zmp_check_depth(e, depth);
        zmp_put_array_head(e, n);
        for (R_xlen_t i = 0; i < n; i++) {
            zmp_encode_element(e, x, i, depth + 1);
            tick(e);
        }
        return;
    }
    case VECSXP: {
        if (zmp_is_class(x, "data.frame")) {
            zmp_encode_data_frame(e, x, depth);
            return;
        }
        if (zmp_is_class(x, "POSIXlt"))
            zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                            "POSIXlt has no MessagePack form; use as.POSIXct()");
        R_xlen_t n = XLENGTH(x);
        SEXP names = PROTECT(Rf_getAttrib(x, R_NamesSymbol));
        zmp_check_depth(e, depth);
        if (check_names(e, names, n)) {
            zmp_put_map(e, R_NilValue, names, x, n, depth + 1);
            UNPROTECT(1);
            return;
        }
        UNPROTECT(1);
        zmp_put_array_head(e, n);
        for (R_xlen_t i = 0; i < n; i++) {
            zmp_encode_value(e, VECTOR_ELT(x, i), depth + 1);
            tick(e);
        }
        return;
    }
    default:
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        TYPEOF(x) == CPLXSXP ? "complex numbers have no MessagePack form"
                        : TYPEOF(x) == CLOSXP || TYPEOF(x) == BUILTINSXP || TYPEOF(x) == SPECIALSXP
                            ? "functions have no MessagePack form"
                        : TYPEOF(x) == ENVSXP ? "environments have no MessagePack form"
                        : TYPEOF(x) == EXTPTRSXP ? "external pointers have no MessagePack form"
                        : TYPEOF(x) == S4SXP ? "S4 objects have no MessagePack form"
                        : "this R type has no MessagePack form");
    }
}

/* ---- the parts later stages fill ------------------------------------------------- */

/* Whether x has a class besides "AsIs", which only marks a value as not to
 * be unboxed. */
static int has_class(SEXP x)
{
    if (!Rf_isObject(x))
        return 0;
    SEXP klass = Rf_getAttrib(x, R_ClassSymbol);
    if (TYPEOF(klass) != STRSXP)
        return 0;
    for (R_xlen_t i = 0; i < XLENGTH(klass); i++)
        if (strcmp(CHAR(STRING_ELT(klass, i)), "AsIs") != 0)
            return 1;
    return 0;
}

/* A column the data frame encoder can write row by row: an atomic vector
 * or a list, one element per row, and not something whose elements are
 * not rows -- a matrix, a data frame, POSIXlt (a list of fields), a
 * msgpack_map or msgpack_ext (#52), a list of a class no as_msgpack()
 * method converted, such as a vctrs record (#52 again: a list's elements
 * are its fields, and in a frame with as many rows as fields row i was
 * given field i whole), or a msgpack_bigint that is not text (#60). nr is
 * the row names' count; converted says whether as_msgpack() made col. */
static void check_column(zmp_encoder *e, SEXP col, R_xlen_t nr, int converted)
{
    switch (TYPEOF(col)) {
    case LGLSXP:
    case INTSXP:
    case REALSXP:
    case STRSXP:
    case VECSXP:
        break;
    default:
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        "a data frame column of this type has no MessagePack form");
    }
    if (Rf_isS4(col))
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        "S4 objects have no MessagePack form; give the class an as_msgpack() method");
    if (Rf_getAttrib(col, R_DimSymbol) != R_NilValue)
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        "a data frame column that is a matrix has no MessagePack form");
    if (zmp_is_class(col, "data.frame"))
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        "a data frame column that is a data frame has no MessagePack form");
    if (zmp_is_class(col, "POSIXlt"))
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        "a data frame column that is POSIXlt has no MessagePack form; use as.POSIXct()");
    if (zmp_is_class(col, "msgpack_map") || zmp_is_class(col, "msgpack_ext"))
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        "a data frame column that is a msgpack_map or msgpack_ext has no MessagePack form");
    if (zmp_is_class(col, "msgpack_bigint") && TYPEOF(col) != STRSXP)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, BIGINT_NOT_TEXT);
    if (TYPEOF(col) == VECSXP && !converted && has_class(col))
        zmp_fail_encode(e, ZMP_ERR_UNSUPPORTED_TYPE,
                        "a data frame column that is a classed list has no row-by-row form; "
                        "give the class an as_msgpack() method, or unclass() the column");
    if (XLENGTH(col) != nr)
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE,
                        "a data frame column's length is not the frame's number of rows");
}

/* A data frame as an array of one map per row, each map's keys the column
 * names in the deterministic order, written once and reused for every row
 * (design section 7.1). NA is nil and the key stays; row names are not
 * written, but they give the number of rows, which a column's own length
 * need not (#52). A column of a class the encoder does not know goes
 * through as_msgpack() once, whole, and row i is element i of the result
 * (#54); a list column's cells are encoded as values. depth is the array's
 * level: rows are one below it and cells two. */
void zmp_encode_data_frame(zmp_encoder *e, SEXP x, int depth)
{
    R_xlen_t nc = XLENGTH(x);
    SEXP names = PROTECT(Rf_getAttrib(x, R_NamesSymbol));
    if (nc && (TYPEOF(names) != STRSXP || !check_names(e, names, nc)))
        zmp_fail_encode(e, ZMP_ERR_INVALID_VALUE, "a data frame's columns need names");
    /* Rf_getAttrib() expands compact row names, c(NA, -n), to a compact
     * 1:n without allocating n integers. */
    SEXP rn = PROTECT(Rf_getAttrib(x, R_RowNamesSymbol));
    R_xlen_t nr = Rf_xlength(rn);
    UNPROTECT(1);
    /* Each column as it will be written, converted and checked. */
    SEXP cols = PROTECT(Rf_allocVector(VECSXP, nc));
    for (R_xlen_t j = 0; j < nc; j++) {
        int converted;
        SEXP col = PROTECT(zmp_convert(e, VECTOR_ELT(x, j), &converted));
        check_column(e, col, nr, converted);
        SET_VECTOR_ELT(cols, j, col);
        UNPROTECT(1);
    }
    /* The rows are a level only when there is one: a zero-row frame is
     * `90`, list()'s bytes, one level as the decoder counts it (#72). */
    zmp_check_depth(e, depth);
    if (nr > 0)
        zmp_check_depth(e, depth + 1);

    /* The keys, sorted and checked once. */
    const void *vmax = vmaxget();
    zmp_entry *keys = (zmp_entry *) R_alloc((size_t) nc + 1, sizeof(zmp_entry));
    for (R_xlen_t j = 0; j < nc; j++) {
        keys[j].key = (const uint8_t *) utf8_of(e, STRING_ELT(names, j), &keys[j].key_len);
        keys[j].index = j;
        tick(e);
    }
    sort_entries(e, keys, nc, text_cmp);
    for (R_xlen_t j = 1; j < nc; j++)
        if (text_cmp(&keys[j - 1], &keys[j]) == 0)
            zmp_fail_encode(e, ZMP_ERR_DUPLICATE_KEY, "two data frame columns have the same name");

    zmp_put_array_head(e, nr);
    for (R_xlen_t i = 0; i < nr; i++) {
        put_map_head(e, nc);
        for (R_xlen_t k = 0; k < nc; k++) {
            put_str_head(e, keys[k].key_len);
            zmp_put(e, keys[k].key, keys[k].key_len);
            SEXP col = VECTOR_ELT(cols, keys[k].index);
            if (TYPEOF(col) == VECSXP)
                zmp_encode_value(e, VECTOR_ELT(col, i), depth + 2);
            else
                zmp_encode_element(e, col, i, depth + 2);
            tick(e);
        }
        if (nc == 0)
            tick(e);
    }
    vmaxset(vmax);
    UNPROTECT(2);
}

/* ---- entry point ------------------------------------------------------------------ */

/* opts: sequence, auto_unbox, max_depth, floats (0 double, 1 shortest),
 * native_utf8 (whether the session's native encoding is UTF-8, from
 * l10n_info()). */
SEXP zmp_encode_raw(SEXP x, SEXP opts, SEXP call, SEXP ns)
{
    if (TYPEOF(opts) != INTSXP || XLENGTH(opts) != 5 || TYPEOF(ns) != ENVSXP)
        Rf_error("zmp_encode_raw: arguments must be validated in R");
    const int *o = INTEGER(opts);
    int sequence = o[0];
    zmp_encoder e;
    memset(&e, 0, sizeof e);
    e.auto_unbox = o[1];
    e.max_depth = o[2];
    e.floats_shortest = o[3];
    e.native_utf8 = o[4];
    e.call = call;
    e.ns = ns;
    if (e.max_depth < 1 || e.max_depth > ZMP_MAX_DEPTH_CAP)
        Rf_error("zmp_encode_raw: limits must be validated in R");
    if (sequence && TYPEOF(x) != VECSXP)
        Rf_error("zmp_encode_raw: arguments must be validated in R");

    zb_status st;
    SEXP owner = PROTECT(zb_r_buf_new(0, 0, &st));
    if (st)
        zmp_fail_encode(&e, ZMP_ERR_UNREPRESENTABLE, "not enough memory for the encoding");
    e.out = zb_r_buf_get(owner);

    R_xlen_t items = sequence ? XLENGTH(x) : 1;
    for (R_xlen_t i = 0; i < items; i++) {
        zmp_encode_value(&e, sequence ? VECTOR_ELT(x, i) : x, 1);
        tick(&e);
    }
    if (e.out->len > (size_t) R_XLEN_T_MAX)
        zmp_fail_encode(&e, ZMP_ERR_UNREPRESENTABLE, "the encoding is longer than an R vector can be");
    SEXP out = PROTECT(zb_r_buf_to_raw(e.out));
    zb_r_buf_free(owner);
    UNPROTECT(2);
    return out;
}
