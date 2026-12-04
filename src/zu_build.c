/* The build phase: CBOR to R, design section 6.
 *
 * It runs only after zu_check() has accepted the whole input, and trusts
 * nothing but what the check established: the input is well-formed and
 * valid, no deeper than max_depth, and plan->counts holds every container's
 * element count in preorder, which is the order this recursion meets them.
 * So no length header is read for allocation here, and the recursion depth
 * is bounded by max_depth (at most ZU_MAX_DEPTH_CAP).
 *
 * Every TinyCBOR accessor is still called only after the item's type has
 * been checked: under -DNDEBUG a violated precondition is unreachable(), not
 * an assert (design section 13, trap 3).
 *
 * Faults the check cannot see -- values R cannot hold, a tag 0 string that
 * is not RFC 3339 -- are raised from here through zu_raise_fault() in R, which
 * longjmps. That is safe because everything held is either PROTECTed or
 * R_alloc()ed (design section 12). */

#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "zu_cbor.h"

#define ZU_INTERRUPT_EVERY 65536u

/* Bignum payloads longer than this stay cbor_tag: decimal conversion is
 * quadratic in the length (design section 6.6). */
#define ZU_BIGNUM_MAX_BYTES 128

enum { SIMPLIFY_PRESERVE, SIMPLIFY_NONE };
enum { KEYS_AUTO, KEYS_MAP, KEYS_STRING };
enum { TAGS_CONVERT, TAGS_KEEP };
enum { BIG_BIGINT, BIG_DOUBLE, BIG_ERROR };

/* What an element is, for the array lattice (design section 6.3). A float
 * and an integer-valued double are different kinds even though both are R
 * doubles: the lattice must not decide from a value's magnitude what type
 * its neighbours become. */
enum {
    K_NULL, K_LGL, K_INT, K_INTDBL, K_FLOAT, K_BIGINT, K_STR,
    K_POSIXCT, K_DATE, K_OTHER, K_ROW, K_COUNT
};
/* K_ROW is a map that became a named list with every key text: in the
 * lattice it is K_OTHER, and under data_frame = TRUE an array of nothing
 * else is a data frame (design section 6.10). */

typedef struct {
    const uint8_t *buf;
    const zu_plan *plan;
    size_t next_count;
    int simplify, map_keys, tags, big_integers, duplicate_keys;
    SEXP call;
    uint64_t items;
    const double *handler_tags;     /* sorted; NULL when there are no handlers */
    R_xlen_t n_handlers;
    SEXP handlers;                  /* the functions, in handler_tags' order */
    SEXP ns;
    int data_frame;                 /* nonzero: arrays of rows become data frames */
    int frame_off;                  /* nonzero: the next array is an ndarray's
                                     * elements, which never become one */
    double max_cells;
    const int *row_kinds;           /* the value kinds of the last K_ROW built */
    int stream;                     /* nonzero: a fault is returned, not raised */
    SEXP out;                       /* zucbor_decode()'s result, fault in slot 0 */
    SEXP memo;                      /* list(keys, hashes): converted-key hashes */
    size_t memo_n;
    uint64_t seed[2];               /* the converted-key hash's key, per call */
} zu_builder;

static SEXP build(zu_builder *b, CborValue *it, int *kind);
static SEXP as_is(SEXP x);
static SEXP find_handler(const zu_builder *b, CborTag tag);
static size_t next_count(zu_builder *b, const uint8_t *at);

/* ---- faults ---------------------------------------------------------------- */

/* Raises f with the user's call. In stream mode (cbor_read_seq(each =)) it
 * is left in the result instead, and the R error only unwinds to
 * zucbor_decode(), which returns it with the items built before it: R then
 * hands those to `each` before raising it at its stream offset (#102). */
static void raise_fault(zu_builder *b, const zu_fault *f)
{
    SEXP fault = PROTECT(zu_fault_sexp(f));
    if (b->stream) {
        SET_VECTOR_ELT(b->out, 0, fault);
        Rf_error("zucbor: build fault");
    }
    SEXP name = PROTECT(Rf_mkString("zucbor"));
    SEXP ns = PROTECT(R_FindNamespace(name));
    /* The call is data: quote it so evaluating the expression cannot run it. */
    SEXP quoted = PROTECT(Rf_lang2(Rf_install("quote"), b->call));
    SEXP expr = PROTECT(Rf_lang3(Rf_install("zu_raise_fault"), fault, quoted));
    Rf_eval(expr, ns);
    UNPROTECT(5);
    Rf_error("zucbor: zu_raise_fault() returned");
}

static void fail_build(zu_builder *b, const char *status, const char *detail, const uint8_t *at)
{
    zu_fault f;
    f.status = status;
    f.detail = detail;
    f.offset = at ? (double)(at - b->buf) : NA_REAL;
    f.limit = NULL;
    f.limit_value = NA_REAL;
    raise_fault(b, &f);
}

/* TinyCBOR failing on input the check accepted is a bug in zucbor. */
static void internal(zu_builder *b, CborError err, const uint8_t *at)
{
    const char *name = zu_cbor_status_name(err);
    fail_build(b, name ? name : "CborUnknownError", cbor_error_string(err), at);
}

/* ---- scalars ------------------------------------------------------------------ */

/* The only place a CHARSXP is made from CBOR text, so values, names and keys
 * share the two guards (the zujson invariant, design section 6.8). */
static SEXP zu_mkchar(zu_builder *b, const char *s, size_t n, const uint8_t *at)
{
    if (n > INT_MAX)
        fail_build(b, ZU_ERR_STRING_TOO_LONG, "text string longer than an R string can be", at);
    if (n && memchr(s, 0, n))
        fail_build(b, ZU_ERR_NUL_IN_TEXT, "text string contains U+0000", at);
    return Rf_mkCharLenCE(s, (int) n, CE_UTF8);
}

static SEXP scalar_bigint(const char *dec)
{
    SEXP out = PROTECT(Rf_mkString(dec));
    Rf_setAttrib(out, R_ClassSymbol, Rf_mkString("cbor_bigint"));
    UNPROTECT(1);
    return out;
}

/* An integer of value (negative ? -1 - raw : raw), design section 6.2. */
static SEXP integer_value(zu_builder *b, uint64_t raw, int negative, int *kind,
                          const uint8_t *at)
{
    if (!negative ? raw <= (uint64_t) INT_MAX : raw <= (uint64_t) INT_MAX - 1) {
        *kind = K_INT;
        return Rf_ScalarInteger(negative ? -1 - (int) raw : (int) raw);
    }
    const uint64_t two53 = UINT64_C(1) << 53;
    if (!negative ? raw <= two53 : raw <= two53 - 1) {
        *kind = K_INTDBL;
        return Rf_ScalarReal(negative ? -1.0 - (double) raw : (double) raw);
    }
    if (b->big_integers == BIG_ERROR)
        fail_build(b, ZU_ERR_BIG_INTEGER, "integer beyond 2^53 with big_integers = \"error\"", at);
    if (b->big_integers == BIG_DOUBLE) {
        *kind = K_INTDBL;
        if (!negative)
            return Rf_ScalarReal((double) raw);
        return Rf_ScalarReal(raw == UINT64_MAX ? -18446744073709551616.0
                                               : -(double)(raw + 1));
    }
    char dec[24];
    if (negative) {
        /* -1 - raw, printed as the magnitude raw + 1. */
        dec[0] = '-';
        if (raw == UINT64_MAX)
            memcpy(dec + 1, "18446744073709551616", 21);
        else
            zu_u64_to_dec(raw + 1, dec + 1);
    } else {
        zu_u64_to_dec(raw, dec);
    }
    *kind = K_BIGINT;
    return scalar_bigint(dec);
}

static SEXP classed_real(double v, const char *cls, int with_tz)
{
    SEXP out = PROTECT(Rf_ScalarReal(v));
    if (with_tz) {
        SEXP klass = PROTECT(Rf_allocVector(STRSXP, 2));
        SET_STRING_ELT(klass, 0, Rf_mkChar("POSIXct"));
        SET_STRING_ELT(klass, 1, Rf_mkChar("POSIXt"));
        Rf_setAttrib(out, R_ClassSymbol, klass);
        SEXP tz = PROTECT(Rf_mkString("UTC"));
        Rf_setAttrib(out, Rf_install("tzone"), tz);
        UNPROTECT(2);
    } else {
        Rf_setAttrib(out, R_ClassSymbol, Rf_mkString(cls));
    }
    UNPROTECT(1);
    return out;
}

/* The text or bytes of the string at *it, joined across chunks, advancing
 * *it past it. Text is R_alloc()ed; bytes go straight into a RAWSXP. */
static const char *read_text(zu_builder *b, CborValue *it, size_t *n)
{
    const uint8_t *at = cbor_value_get_next_byte(it);
    size_t len;
    CborError err;
    /* A definite-length string is one chunk: point into the input, which
     * outlives the .Call, rather than measure and copy it. Callers use the
     * length, never a terminator. */
    if (cbor_value_is_length_known(it)) {
        const char *p;
        (void) cbor_value_begin_string_iteration(it);
        err = cbor_value_get_text_string_chunk(it, &p, &len, it);
        if (err)
            internal(b, err, at);
        err = cbor_value_finish_string_iteration(it);
        if (err)
            internal(b, err, at);
        *n = len;
        return p;
    }
    err = cbor_value_calculate_string_length(it, &len);
    if (err)
        internal(b, err, at);
    char *buf = (char *) R_alloc(len + 1, 1);
    size_t cap = len + 1;
    err = cbor_value_copy_text_string(it, buf, &cap, it);
    if (err)
        internal(b, err, at);
    *n = len;
    return buf;
}

static SEXP read_bytes(zu_builder *b, CborValue *it)
{
    const uint8_t *at = cbor_value_get_next_byte(it);
    size_t len;
    CborError err = cbor_value_calculate_string_length(it, &len);
    if (err)
        internal(b, err, at);
    if (len > (size_t) R_XLEN_T_MAX)
        fail_build(b, ZU_ERR_STRING_TOO_LONG, "byte string longer than an R vector can be", at);
    SEXP out = PROTECT(Rf_allocVector(RAWSXP, (R_xlen_t) len));
    size_t cap = len;
    err = cbor_value_copy_byte_string(it, RAW(out), &cap, it);
    if (err)
        internal(b, err, at);
    UNPROTECT(1);
    return out;
}

static double read_float(CborValue *it)
{
    double d = 0;
    switch (cbor_value_get_type(it)) {
    case CborHalfFloatType: {
        uint16_t h;
        cbor_value_get_half_float(it, &h);
        d = zu_half_to_double(h);
        break;
    }
    case CborFloatType: {
        float f;
        cbor_value_get_float(it, &f);
        d = f;
        break;
    }
    default:
        cbor_value_get_double(it, &d);
    }
    /* Every NaN is R's NaN: a payload whose low word is 1954 would
     * otherwise be NA_real_ (#103, design section 6.1). A typed array keeps
     * every bit instead, so that NA_real_ survives a round trip. */
    return ISNAN(d) ? R_NaN : d;
}

static void advance(zu_builder *b, CborValue *it, const uint8_t *at)
{
    CborError err = cbor_value_advance_fixed(it);
    if (err)
        internal(b, err, at);
}

/* ---- tags ------------------------------------------------------------------------ */

static SEXP make_tag(zu_builder *b, CborTag tag, SEXP value, const uint8_t *at)
{
    PROTECT(value);
    if (tag > (UINT64_C(1) << 53))
        fail_build(b, ZU_ERR_TAG_TOO_LARGE, "tag number beyond 2^53", at);
    const char *names[] = {"tag", "value", ""};
    SEXP out = PROTECT(Rf_mkNamed(VECSXP, names));
    SET_VECTOR_ELT(out, 0, Rf_ScalarReal((double) tag));
    SET_VECTOR_ELT(out, 1, value);
    Rf_setAttrib(out, R_ClassSymbol, Rf_mkString("cbor_tag"));
    UNPROTECT(2);
    return out;
}

/* Tag 2 or 3 with its byte string (design section 6.6). */
static SEXP bignum(zu_builder *b, CborTag tag, CborValue *it, int *kind, const uint8_t *at)
{
    SEXP bytes = PROTECT(read_bytes(b, it));
    size_t n = (size_t) XLENGTH(bytes);
    const uint8_t *p = RAW(bytes);
    int negative = tag == 3;
    SEXP out;

    if (n > ZU_BIGNUM_MAX_BYTES) {
        *kind = K_OTHER;
        out = make_tag(b, tag, bytes, at);
        UNPROTECT(1);
        return out;
    }
    while (n && *p == 0) {
        p++;
        n--;
    }
    if (n <= 8) {
        uint64_t v = 0;
        for (size_t i = 0; i < n; i++)
            v = (v << 8) | p[i];
        out = integer_value(b, v, negative, kind, at);
        UNPROTECT(1);
        return out;
    }
    /* Beyond 2^64, so beyond 2^53: big_integers decides. */
    if (b->big_integers == BIG_ERROR)
        fail_build(b, ZU_ERR_BIG_INTEGER, "bignum beyond 2^53 with big_integers = \"error\"", at);
    const char *dec = zu_magnitude_to_dec(p, n, negative, negative);
    if (b->big_integers == BIG_DOUBLE) {
        *kind = K_INTDBL;
        /* strtod(), not R_strtod(): the C library's is correctly rounded;
         * R's is not where long double is only a double (macOS arm64). R
         * keeps LC_NUMERIC at "C", so the decimal point is '.'. */
        out = Rf_ScalarReal(strtod(dec, NULL));
    } else {
        *kind = K_BIGINT;
        out = scalar_bigint(dec);
    }
    UNPROTECT(1);
    return out;
}

/* ---- typed and multi-dimensional arrays (RFC 8746, Stage 12) ------------------ */

static uint64_t load_uint(const uint8_t *p, int size, int little)
{
    uint64_t v = 0;
    for (int i = 0; i < size; i++)
        v = (v << 8) | p[little ? size - 1 - i : i];
    return v;
}

/* Two's complement of `bits` bits, without relying on how C converts an
 * out-of-range unsigned value to a signed one. */
static int64_t sign_extend(uint64_t v, int bits)
{
    if (bits < 64 && (v >> (bits - 1)) & 1)
        return -(int64_t)((~v & ((UINT64_C(1) << bits) - 1)) + 1);
    if (bits == 64 && (v >> 63))
        return -(int64_t)(~v) - 1;
    return (int64_t) v;
}

/* Tags 64-82 and 84-86 (not 76): one byte string, decoded to an atomic
 * vector in one pass, byte by byte, so the platform's own byte order never
 * matters. 8- and 16-bit integers and signed 32-bit become integer (the
 * sint32 INT_MIN is R's NA_integer_, which is how cbor_encode() writes
 * it); unsigned 32-bit and the 64-bit integers become double while every
 * element is within 2^53, else follow big_integers, as single integers do
 * (design section 6.2). Floats become double exactly, every bit kept. */
static SEXP typed_array(zu_builder *b, CborTag tag, CborValue *it, int *kind, const uint8_t *at)
{
    SEXP bytes = PROTECT(read_bytes(b, it));
    int size = zu_typed_size(tag);
    int is_float = (tag & 16) != 0, is_signed = (tag & 8) != 0;
    int little = size > 1 && (tag & 4) != 0;
    R_xlen_t n = XLENGTH(bytes) / size;
    const uint8_t *p = RAW(bytes);
    SEXP out;
    *kind = K_OTHER;

    if (is_float) {
        out = PROTECT(Rf_allocVector(REALSXP, n));
        double *d = REAL(out);
        for (R_xlen_t i = 0; i < n; i++) {
            uint64_t v = load_uint(p + i * size, size, little);
            if (size == 2) {
                d[i] = zu_half_to_double((uint16_t) v);
            } else if (size == 4) {
                uint32_t u = (uint32_t) v;
                float f;
                memcpy(&f, &u, sizeof f);
                d[i] = f;
            } else {
                memcpy(&d[i], &v, sizeof v);
            }
        }
    } else if (size <= 2 || (size == 4 && is_signed)) {
        out = PROTECT(Rf_allocVector(INTSXP, n));
        int *v = INTEGER(out);
        for (R_xlen_t i = 0; i < n; i++) {
            uint64_t u = load_uint(p + i * size, size, little);
            v[i] = (int)(is_signed ? sign_extend(u, 8 * size) : (int64_t) u);
        }
    } else {
        const uint64_t two53 = UINT64_C(1) << 53;
        int fits = 1;
        for (R_xlen_t i = 0; i < n && fits; i++) {
            uint64_t u = load_uint(p + i * size, size, little);
            if (is_signed) {
                int64_t s = sign_extend(u, 64);
                fits = s >= -(int64_t) two53 && s <= (int64_t) two53;
            } else {
                fits = u <= two53;
            }
        }
        if (!fits && b->big_integers == BIG_ERROR)
            fail_build(b, ZU_ERR_BIG_INTEGER, "typed array element beyond 2^53 with big_integers = \"error\"", at);
        if (fits || b->big_integers == BIG_DOUBLE) {
            out = PROTECT(Rf_allocVector(REALSXP, n));
            for (R_xlen_t i = 0; i < n; i++) {
                uint64_t u = load_uint(p + i * size, size, little);
                REAL(out)[i] = is_signed ? (double) sign_extend(u, 64) : (double) u;
            }
        } else {
            out = PROTECT(Rf_allocVector(STRSXP, n));
            for (R_xlen_t i = 0; i < n; i++) {
                uint64_t u = load_uint(p + i * size, size, little);
                char dec[24];
                if (is_signed && (u >> 63)) {
                    dec[0] = '-';
                    zu_u64_to_dec(~u + 1, dec + 1);     /* the magnitude, 2^63 included */
                } else {
                    zu_u64_to_dec(u, dec);
                }
                SET_STRING_ELT(out, i, Rf_mkChar(dec));
            }
            Rf_setAttrib(out, R_ClassSymbol, Rf_mkString("cbor_bigint"));
        }
    }
    out = as_is(out);
    UNPROTECT(2);
    return out;
}

/* x's class without the "AsIs" that as_is() put first. */
static void strip_as_is(SEXP x)
{
    SEXP old = PROTECT(Rf_getAttrib(x, R_ClassSymbol));
    if (TYPEOF(old) == STRSXP && XLENGTH(old) >= 1 && strcmp(CHAR(STRING_ELT(old, 0)), "AsIs") == 0) {
        R_xlen_t n = XLENGTH(old) - 1;
        if (n == 0) {
            Rf_setAttrib(x, R_ClassSymbol, R_NilValue);
        } else {
            SEXP klass = PROTECT(Rf_allocVector(STRSXP, n));
            for (R_xlen_t i = 0; i < n; i++)
                SET_STRING_ELT(klass, i, STRING_ELT(old, i + 1));
            Rf_setAttrib(x, R_ClassSymbol, klass);
            UNPROTECT(1);
        }
    }
    UNPROTECT(1);
}

/* el, read in row-major order, rewritten in R's column-major order. */
static SEXP to_column_major(SEXP el, const int *dim, int nd)
{
    R_xlen_t n = XLENGTH(el);
    SEXP out = PROTECT(Rf_allocVector(TYPEOF(el), n));
    DUPLICATE_ATTRIB(out, el);
    R_xlen_t *idx = (R_xlen_t *) R_alloc((size_t) nd, sizeof(R_xlen_t));
    R_xlen_t *stride = (R_xlen_t *) R_alloc((size_t) nd, sizeof(R_xlen_t));
    for (int k = 0; k < nd; k++) {
        idx[k] = 0;
        stride[k] = k ? stride[k - 1] * dim[k - 1] : 1;
    }
    R_xlen_t c = 0;
    for (R_xlen_t r = 0; r < n; r++) {
        switch (TYPEOF(el)) {
        case LGLSXP: LOGICAL(out)[c] = LOGICAL(el)[r]; break;
        case INTSXP: INTEGER(out)[c] = INTEGER(el)[r]; break;
        case REALSXP: REAL(out)[c] = REAL(el)[r]; break;
        case STRSXP: SET_STRING_ELT(out, c, STRING_ELT(el, r)); break;
        case VECSXP: SET_VECTOR_ELT(out, c, VECTOR_ELT(el, r)); break;
        default: break;
        }
        /* The next row-major index: the last dimension moves fastest. */
        for (int k = nd - 1; k >= 0; k--) {
            idx[k]++;
            c += stride[k];
            if (idx[k] < dim[k])
                break;
            c -= stride[k] * dim[k];
            idx[k] = 0;
        }
    }
    UNPROTECT(1);
    return out;
}

/* Tags 40 (row-major) and 1040 (column-major): [dimensions, elements],
 * whose shape the check has proved. The elements are built as any array
 * or typed array is, then given R's dim attribute; tag 40's are reordered
 * into R's order. If a tag handler made the elements something other than
 * a vector of the right length, the tag stays a cbor_tag. */
static SEXP build_ndarray(zu_builder *b, CborTag tag, CborValue *it, int *kind, const uint8_t *at)
{
    CborValue outer, dv;
    (void) next_count(b, at);                    /* 2, by the check */
    CborError err = cbor_value_enter_container(it, &outer);
    if (err)
        internal(b, err, at);
    size_t nd = next_count(b, at);
    SEXP dim = PROTECT(Rf_allocVector(INTSXP, (R_xlen_t) nd));
    double product = 1;
    err = cbor_value_enter_container(&outer, &dv);
    if (err)
        internal(b, err, at);
    for (size_t k = 0; k < nd; k++) {
        const uint8_t *d_at = cbor_value_get_next_byte(&dv);
        uint64_t d;
        cbor_value_get_raw_integer(&dv, &d);
        if (d > (uint64_t) INT_MAX)
            fail_build(b, ZU_ERR_DIMENSION, "an array dimension beyond what R allows", d_at);
        INTEGER(dim)[k] = (int) d;
        product *= (double) d;
        advance(b, &dv, d_at);
    }
    err = cbor_value_leave_container(&outer, &dv);
    if (err)
        internal(b, err, at);
    /* A handler's result may be shared, so it is not modified in place. */
    int shared = 0;
    if (cbor_value_is_tag(&outer)) {
        CborTag t;
        cbor_value_get_tag(&outer, &t);
        shared = find_handler(b, t) != R_NilValue;
    }
    int inner;
    b->frame_off = cbor_value_is_array(&outer);
    SEXP el = PROTECT(build(b, &outer, &inner));
    b->frame_off = 0;
    err = cbor_value_leave_container(it, &outer);
    if (err)
        internal(b, err, at);
    *kind = K_OTHER;

    int vector = (Rf_isVectorAtomic(el) && TYPEOF(el) != RAWSXP && TYPEOF(el) != CPLXSXP)
                 || (TYPEOF(el) == VECSXP && Rf_getAttrib(el, R_ClassSymbol) == R_NilValue);
    if (!vector || (double) XLENGTH(el) != product) {
        SEXP content = PROTECT(Rf_allocVector(VECSXP, 2));
        SET_VECTOR_ELT(content, 0, dim);
        SET_VECTOR_ELT(content, 1, el);
        SEXP out = make_tag(b, tag, content, at);
        UNPROTECT(3);
        return out;
    }
    SEXP out = el;
    if (tag == 40 && nd > 1)
        out = to_column_major(el, INTEGER(dim), (int) nd);
    PROTECT(out);
    if (out == el && shared) {
        out = Rf_shallow_duplicate(el);
        UNPROTECT(1);
        PROTECT(out);
    }
    strip_as_is(out);
    Rf_setAttrib(out, R_DimSymbol, dim);
    UNPROTECT(3);
    return out;
}

/* The caller's handler for this tag, or R_NilValue. Handler names are
 * whole numbers up to 2^53, so a larger tag, which a double would round,
 * has none. */
static SEXP find_handler(const zu_builder *b, CborTag tag)
{
    if (!b->n_handlers || tag > (UINT64_C(1) << 53))
        return R_NilValue;
    double t = (double) tag;
    R_xlen_t lo = 0, hi = b->n_handlers;
    while (lo < hi) {
        R_xlen_t mid = lo + (hi - lo) / 2;
        if (b->handler_tags[mid] < t)
            lo = mid + 1;
        else
            hi = mid;
    }
    return lo < b->n_handlers && b->handler_tags[lo] == t ? VECTOR_ELT(b->handlers, lo)
                                                          : R_NilValue;
}

/* zu_run_handler(handler, value, tag, call) in R, which wraps an error as
 * zucbor_handler_error. User code runs here, in the middle of the build:
 * that is safe because everything the build holds is PROTECTed or
 * R_alloc()ed (design section 12), and the input was checked whole before
 * the first handler ran. The arguments are bound in a fresh environment,
 * so nothing is evaluated twice and a traceback shows names, not values. */
static SEXP run_handler(zu_builder *b, SEXP handler, CborTag tag, SEXP value)
{
    PROTECT(value);
    SEXP env = PROTECT(R_NewEnv(b->ns, FALSE, 4));
    SEXP s_handler = Rf_install("handler"), s_value = Rf_install("value");
    SEXP s_tag = Rf_install("tag"), s_call = Rf_install("call");
    Rf_defineVar(s_handler, handler, env);
    Rf_defineVar(s_value, value, env);
    SEXP t = PROTECT(Rf_ScalarReal((double) tag));
    Rf_defineVar(s_tag, t, env);
    Rf_defineVar(s_call, b->call, env);
    SEXP expr = PROTECT(Rf_lang5(Rf_install("zu_run_handler"), s_handler, s_value, s_tag, s_call));
    SEXP out = Rf_eval(expr, env);
    UNPROTECT(4);
    return out;
}

static SEXP build_tag(zu_builder *b, CborValue *it, int *kind)
{
    const uint8_t *at = cbor_value_get_next_byte(it);
    CborTag tag;
    cbor_value_get_tag(it, &tag);
    advance(b, it, at);

    /* A handler wins over the conversions below and over tags = "keep". It
     * gets the content as decoded with the same options. */
    SEXP handler = find_handler(b, tag);
    if (handler != R_NilValue) {
        int inner;
        SEXP value = build(b, it, &inner);
        *kind = K_OTHER;
        return run_handler(b, handler, tag, value);
    }

    if (b->tags == TAGS_KEEP) {
        int inner;
        SEXP value = build(b, it, &inner);
        *kind = K_OTHER;
        return make_tag(b, tag, value, at);
    }

    CborType type = cbor_value_get_type(it);
    switch (tag) {
    case 55799:
        return build(b, it, kind);
    case 0: {
        size_t n;
        const char *s = read_text(b, it, &n);
        double secs;
        if (zu_parse_rfc3339(s, n, &secs))     /* the check refused it */
            internal(b, CborErrorInternalError, at);
        *kind = K_POSIXCT;
        return classed_real(secs, NULL, 1);
    }
    case 1: {
        double secs;
        if (type == CborIntegerType) {
            uint64_t raw;
            cbor_value_get_raw_integer(it, &raw);
            secs = cbor_value_is_negative_integer(it) ? -1.0 - (double) raw : (double) raw;
        } else {
            secs = read_float(it);
        }
        advance(b, it, at);
        *kind = K_POSIXCT;
        return classed_real(secs, NULL, 1);
    }
    case 2:
    case 3:
        return bignum(b, tag, it, kind, at);
    case 40:
    case 1040:
        return build_ndarray(b, tag, it, kind, at);
    case 100: {
        uint64_t raw;
        cbor_value_get_raw_integer(it, &raw);
        double days = cbor_value_is_negative_integer(it) ? -1.0 - (double) raw : (double) raw;
        advance(b, it, at);
        *kind = K_DATE;
        return classed_real(days, "Date", 0);
    }
    case 1004: {
        size_t n;
        const char *s = read_text(b, it, &n);
        double days;
        if (zu_parse_full_date(s, n, &days))   /* the check refused it */
            internal(b, CborErrorInternalError, at);
        *kind = K_DATE;
        return classed_real(days, "Date", 0);
    }
    default: {
        /* RFC 8746 typed arrays; binary128 (83, 87) has no R type. */
        if (zu_typed_size(tag) && zu_typed_size(tag) < 16)
            return typed_array(b, tag, it, kind, at);
        int inner;
        SEXP value = build(b, it, &inner);
        *kind = K_OTHER;
        return make_tag(b, tag, value, at);
    }
    }
}

/* ---- arrays ---------------------------------------------------------------------- */

/* Marks a one-element array that simplified to a vector with I(), so that
 * cbor_encode() writes it back as an array rather than unboxing it: CBOR ->
 * R -> CBOR is then a fixed point (design section 6.3). */
static SEXP as_is(SEXP x)
{
    if (XLENGTH(x) != 1)
        return x;
    PROTECT(x);
    /* Reachable through x, but PROTECTed anyway: rchk cannot see
     * reachability through an attribute (zujson learned this first). */
    SEXP old = PROTECT(Rf_getAttrib(x, R_ClassSymbol));
    R_xlen_t n = old == R_NilValue ? 0 : XLENGTH(old);
    SEXP klass = PROTECT(Rf_allocVector(STRSXP, n + 1));
    SET_STRING_ELT(klass, 0, Rf_mkChar("AsIs"));
    for (R_xlen_t i = 0; i < n; i++)
        SET_STRING_ELT(klass, i + 1, STRING_ELT(old, i));
    Rf_setAttrib(x, R_ClassSymbol, klass);
    UNPROTECT(3);
    return x;
}

/* An array's elements, staged. Scalars go into C buffers and cost no R
 * allocation; containers, tags and byte strings are built as R values into
 * `list`. Most arrays simplify to an atomic vector (design section 6.3), so
 * most never need a SEXP per element: Stage 8 measured that as the largest
 * cost of decoding. */
typedef struct {
    R_xlen_t n;
    int *kinds;
    double *num;            /* K_INT, K_INTDBL, K_FLOAT (exact for all three) */
    int *lgl;               /* K_LGL */
    SEXP strs;              /* K_STR, as CHARSXPs; allocated on first use */
    SEXP list;              /* elements built as R values; allocated on first use */
    char *built;            /* nonzero: element i is in list */
} zu_stage;

static SEXP stage_scalar(const zu_stage *st, R_xlen_t i)
{
    switch (st->kinds[i]) {
    case K_INT:
        return Rf_ScalarInteger((int) st->num[i]);
    case K_INTDBL:
    case K_FLOAT:
        return Rf_ScalarReal(st->num[i]);
    case K_LGL:
        return Rf_ScalarLogical(st->lgl[i]);
    case K_STR:
        return Rf_ScalarString(STRING_ELT(st->strs, i));
    default:
        return R_NilValue;
    }
}

static double stage_num(const zu_stage *st, R_xlen_t i)
{
    if (!st->built[i])
        return st->num[i];
    SEXP e = VECTOR_ELT(st->list, i);
    return TYPEOF(e) == INTSXP ? (double) INTEGER(e)[0] : REAL(e)[0];
}

static SEXP stage_charsxp(const zu_stage *st, R_xlen_t i)
{
    return st->built[i] ? STRING_ELT(VECTOR_ELT(st->list, i), 0) : STRING_ELT(st->strs, i);
}

static SEXP decimal_of(const zu_stage *st, R_xlen_t i)
{
    if (st->kinds[i] == K_BIGINT)
        return STRING_ELT(VECTOR_ELT(st->list, i), 0);
    double v = stage_num(st, i);   /* integer-valued, |v| <= 2^53 */
    char dec[24];
    if (v < 0) {
        dec[0] = '-';
        zu_u64_to_dec((uint64_t)(-v), dec + 1);
    } else {
        zu_u64_to_dec((uint64_t) v, dec);
    }
    return Rf_mkChar(dec);
}

/* The staged elements as a list: every element an R value. */
static SEXP stage_list(zu_stage *st)
{
    if (st->list == R_NilValue)
        st->list = Rf_allocVector(VECSXP, st->n);
    PROTECT(st->list);
    for (R_xlen_t i = 0; i < st->n; i++)
        if (!st->built[i] && st->kinds[i] != K_NULL)
            SET_VECTOR_ELT(st->list, i, stage_scalar(st, i));
    UNPROTECT(1);
    return st->list;
}

/* The array lattice, design section 6.3: an atomic vector when the
 * elements agree, the list otherwise. NULL means "a list". */
static SEXP simplify_staged(const zu_stage *st)
{
    R_xlen_t n = st->n;
    const int *kinds = st->kinds;
    int has[K_COUNT] = {0};
    for (R_xlen_t i = 0; i < n; i++)
        has[kinds[i]] = 1;

    if (n == 0)
        return Rf_allocVector(LGLSXP, 0);
    if (has[K_OTHER] || has[K_ROW])
        return R_NilValue;

    /* Logical is a kind of its own: [false, 1.5] is a list, not c(0, 1.5),
     * since a boolean is not a number in CBOR (design section 6.3). */
    int numeric = has[K_INT] || has[K_INTDBL] || has[K_FLOAT];
    int others = has[K_LGL] + has[K_BIGINT] + has[K_STR] + has[K_POSIXCT] + has[K_DATE];
    SEXP out;

    if (!numeric && !others) {                          /* all null */
        out = Rf_allocVector(LGLSXP, n);
        for (R_xlen_t i = 0; i < n; i++)
            LOGICAL(out)[i] = NA_LOGICAL;
        return out;
    }
    if (has[K_LGL] && !numeric && others == 1) {
        out = Rf_allocVector(LGLSXP, n);
        for (R_xlen_t i = 0; i < n; i++)
            LOGICAL(out)[i] = kinds[i] == K_NULL ? NA_LOGICAL
                              : st->built[i] ? LOGICAL(VECTOR_ELT(st->list, i))[0] : st->lgl[i];
        return out;
    }
    if (numeric && !others) {
        int real = has[K_INTDBL] || has[K_FLOAT];
        out = Rf_allocVector(real ? REALSXP : INTSXP, n);
        for (R_xlen_t i = 0; i < n; i++) {
            if (real)
                REAL(out)[i] = kinds[i] == K_NULL ? NA_REAL : stage_num(st, i);
            else
                INTEGER(out)[i] = kinds[i] == K_NULL ? NA_INTEGER : (int) stage_num(st, i);
        }
        return out;
    }
    /* Integer-valued items and at least one wide integer: all exact. */
    if (has[K_BIGINT] && !has[K_FLOAT] && others == 1) {
        out = PROTECT(Rf_allocVector(STRSXP, n));
        for (R_xlen_t i = 0; i < n; i++)
            SET_STRING_ELT(out, i, kinds[i] == K_NULL ? NA_STRING : decimal_of(st, i));
        Rf_setAttrib(out, R_ClassSymbol, Rf_mkString("cbor_bigint"));
        UNPROTECT(1);
        return out;
    }
    if (numeric || others != 1)
        return R_NilValue;
    if (has[K_STR]) {
        out = PROTECT(Rf_allocVector(STRSXP, n));
        for (R_xlen_t i = 0; i < n; i++)
            SET_STRING_ELT(out, i, kinds[i] == K_NULL ? NA_STRING : stage_charsxp(st, i));
        UNPROTECT(1);
        return out;
    }
    /* POSIXct or Date: always built, as tags; keep the first's attributes. */
    int want = has[K_POSIXCT] ? K_POSIXCT : K_DATE;
    SEXP proto = R_NilValue;
    out = PROTECT(Rf_allocVector(REALSXP, n));
    for (R_xlen_t i = 0; i < n; i++) {
        if (kinds[i] == want) {
            REAL(out)[i] = REAL(VECTOR_ELT(st->list, i))[0];
            if (proto == R_NilValue)
                proto = VECTOR_ELT(st->list, i);
        } else {
            REAL(out)[i] = NA_REAL;
        }
    }
    DUPLICATE_ATTRIB(out, proto);
    UNPROTECT(1);
    return out;
}

static size_t next_count(zu_builder *b, const uint8_t *at)
{
    if (b->next_count >= b->plan->n)
        fail_build(b, "CborErrorInternalError", "container plan exhausted", at);
    return b->plan->counts[b->next_count++];
}

static SEXP build_frame(zu_builder *b, SEXP rows, const int *const *row_kinds,
                        R_xlen_t nrow, const uint8_t *at);

static SEXP build_array(zu_builder *b, CborValue *it, int *kind)
{
    const uint8_t *at = cbor_value_get_next_byte(it);
    int may_frame = b->data_frame && !b->frame_off;
    b->frame_off = 0;
    zu_stage st;
    st.n = (R_xlen_t) next_count(b, at);
    size_t m = (size_t) st.n + 1;
    const int **row_kinds = may_frame ? (const int **) R_alloc(m, sizeof(int *)) : NULL;
    int all_rows = may_frame && st.n > 0;
    st.kinds = (int *) R_alloc(m, sizeof(int));
    st.num = (double *) R_alloc(m, sizeof(double));
    st.lgl = (int *) R_alloc(m, sizeof(int));
    st.built = (char *) R_alloc(m, 1);
    memset(st.built, 0, m);
    st.strs = R_NilValue;
    st.list = R_NilValue;
    PROTECT_INDEX strs_ix, list_ix;
    PROTECT_WITH_INDEX(st.strs, &strs_ix);
    PROTECT_WITH_INDEX(st.list, &list_ix);

    CborValue child;
    CborError err = cbor_value_enter_container(it, &child);
    if (err)
        internal(b, err, at);
    for (R_xlen_t i = 0; i < st.n; i++) {
        const uint8_t *el = cbor_value_get_next_byte(&child);
        CborType type = cbor_value_get_type(&child);
        int staged = 1;
        switch (type) {
        case CborIntegerType: {
            uint64_t raw;
            cbor_value_get_raw_integer(&child, &raw);
            int neg = cbor_value_is_negative_integer(&child);
            const uint64_t two53 = UINT64_C(1) << 53;
            if (!neg ? raw <= (uint64_t) INT_MAX : raw <= (uint64_t) INT_MAX - 1) {
                st.kinds[i] = K_INT;
                st.num[i] = neg ? -1.0 - (double) raw : (double) raw;
            } else if (!neg ? raw <= two53 : raw <= two53 - 1) {
                st.kinds[i] = K_INTDBL;
                st.num[i] = neg ? -1.0 - (double) raw : (double) raw;
            } else {
                staged = 0;         /* wide: big_integers decides, in build() */
            }
            if (staged)
                advance(b, &child, el);
            break;
        }
        case CborHalfFloatType:
        case CborFloatType:
        case CborDoubleType:
            st.kinds[i] = K_FLOAT;
            st.num[i] = read_float(&child);
            advance(b, &child, el);
            break;
        case CborBooleanType: {
            bool v;
            cbor_value_get_boolean(&child, &v);
            st.kinds[i] = K_LGL;
            st.lgl[i] = v;
            advance(b, &child, el);
            break;
        }
        case CborNullType:
        case CborUndefinedType:
            st.kinds[i] = K_NULL;
            advance(b, &child, el);
            break;
        case CborTextStringType: {
            size_t len;
            const char *s = read_text(b, &child, &len);
            if (st.strs == R_NilValue) {
                st.strs = Rf_allocVector(STRSXP, st.n);
                REPROTECT(st.strs, strs_ix);
            }
            SET_STRING_ELT(st.strs, i, zu_mkchar(b, s, len, el));
            st.kinds[i] = K_STR;
            break;
        }
        default:
            staged = 0;
        }
        if (staged) {
            if (++b->items % ZU_INTERRUPT_EVERY == 0)
                R_CheckUserInterrupt();
            continue;
        }
        if (st.list == R_NilValue) {
            st.list = Rf_allocVector(VECSXP, st.n);
            REPROTECT(st.list, list_ix);
        }
        SET_VECTOR_ELT(st.list, i, build(b, &child, &st.kinds[i]));
        st.built[i] = 1;
        if (row_kinds)
            row_kinds[i] = st.kinds[i] == K_ROW ? b->row_kinds : NULL;
    }
    err = cbor_value_leave_container(it, &child);
    if (err)
        internal(b, err, at);
    for (R_xlen_t i = 0; all_rows && i < st.n; i++)
        all_rows = st.kinds[i] == K_ROW;

    *kind = K_OTHER;
    if (all_rows) {
        SEXP out = build_frame(b, st.list, row_kinds, st.n, at);
        UNPROTECT(2);
        return out;
    }
    SEXP out = b->simplify == SIMPLIFY_PRESERVE ? simplify_staged(&st) : R_NilValue;
    if (out == R_NilValue)
        out = stage_list(&st);
    else
        out = as_is(out);
    UNPROTECT(2);
    return out;
}

/* ---- data frames ----------------------------------------------------------------- */

static void fail_cells(zu_builder *b, const uint8_t *at)
{
    zu_fault f;
    f.status = ZU_ERR_CELL_LIMIT;
    f.detail = NULL;
    f.offset = (double)(at - b->buf);
    f.limit = "max_cells";
    f.limit_value = b->max_cells;
    raise_fault(b, &f);
}

/* Where name goes in an open-addressed table of cap slots (a power of two)
 * keyed by CHARSXP pointer: R caches CHARSXPs, so equal UTF-8 names are the
 * same pointer, and the pointers are R's, not the adversary's to choose. */
static size_t name_slot(const SEXP *slots, size_t cap, SEXP name)
{
    size_t h = (size_t)(((uintptr_t) name >> 4) * UINT64_C(0x9E3779B97F4A7C15));
    for (size_t i = h & (cap - 1);; i = (i + 1) & (cap - 1))
        if (slots[i] == NULL || slots[i] == name)
            return i;
}

/* An array of rows as a data frame (design section 6.10): the columns are
 * the union of the keys in first-seen order, a missing key is null, and
 * each column goes through the array lattice with the kinds its values
 * were built with. The cell count is checked against max_cells before a
 * column is allocated: rows sharing no keys would otherwise make the frame
 * quadratic in the input (zujson). */
static SEXP build_frame(zu_builder *b, SEXP rows, const int *const *row_kinds,
                        R_xlen_t nrow, const uint8_t *at)
{
    size_t total = 0;
    for (R_xlen_t r = 0; r < nrow; r++)
        total += (size_t) XLENGTH(VECTOR_ELT(rows, r));
    size_t cap = 16;
    while (cap < 2 * total)
        cap *= 2;
    SEXP *slots = (SEXP *) R_alloc(cap, sizeof(SEXP));
    R_xlen_t *slot_col = (R_xlen_t *) R_alloc(cap, sizeof(R_xlen_t));
    SEXP *order = (SEXP *) R_alloc(total + 1, sizeof(SEXP));
    memset(slots, 0, cap * sizeof(SEXP));
    R_xlen_t ncol = 0;
    for (R_xlen_t r = 0; r < nrow; r++) {
        SEXP names = Rf_getAttrib(VECTOR_ELT(rows, r), R_NamesSymbol);
        for (R_xlen_t k = 0; k < XLENGTH(names); k++) {
            SEXP nm = STRING_ELT(names, k);
            size_t i = name_slot(slots, cap, nm);
            if (slots[i] == NULL) {
                slots[i] = nm;
                slot_col[i] = ncol;
                order[ncol++] = nm;
            }
        }
    }
    if ((double) nrow * (double) ncol > b->max_cells)
        fail_cells(b, at);

    /* Every cell is null until a row names it. */
    int *kinds = (int *) R_alloc((size_t) nrow * (size_t) ncol + 1, sizeof(int));
    for (size_t c = 0; c < (size_t) nrow * (size_t) ncol; c++)
        kinds[c] = K_NULL;
    SEXP cols = PROTECT(Rf_allocVector(VECSXP, ncol));
    for (R_xlen_t j = 0; j < ncol; j++)
        SET_VECTOR_ELT(cols, j, Rf_allocVector(VECSXP, nrow));
    for (R_xlen_t r = 0; r < nrow; r++) {
        SEXP row = VECTOR_ELT(rows, r);
        SEXP names = Rf_getAttrib(row, R_NamesSymbol);
        for (R_xlen_t k = 0; k < XLENGTH(row); k++) {
            R_xlen_t j = slot_col[name_slot(slots, cap, STRING_ELT(names, k))];
            SET_VECTOR_ELT(VECTOR_ELT(cols, j), r, VECTOR_ELT(row, k));
            kinds[(size_t) j * (size_t) nrow + (size_t) r] = row_kinds[r][k];
        }
        if (++b->items % ZU_INTERRUPT_EVERY == 0)
            R_CheckUserInterrupt();
    }

    char *built = (char *) R_alloc((size_t) nrow + 1, 1);
    memset(built, 1, (size_t) nrow + 1);
    for (R_xlen_t j = 0; j < ncol; j++) {
        zu_stage st;
        st.n = nrow;
        st.kinds = kinds + (size_t) j * (size_t) nrow;
        st.num = NULL;          /* every value is built: never read */
        st.lgl = NULL;
        st.strs = R_NilValue;
        st.list = VECTOR_ELT(cols, j);
        st.built = built;
        SEXP v = b->simplify == SIMPLIFY_PRESERVE ? simplify_staged(&st) : R_NilValue;
        if (v != R_NilValue)
            SET_VECTOR_ELT(cols, j, v);
    }

    SEXP names = PROTECT(Rf_allocVector(STRSXP, ncol));
    for (R_xlen_t j = 0; j < ncol; j++)
        SET_STRING_ELT(names, j, order[j]);
    Rf_setAttrib(cols, R_NamesSymbol, names);
    SEXP rn = PROTECT(Rf_allocVector(INTSXP, 2));
    INTEGER(rn)[0] = NA_INTEGER;
    INTEGER(rn)[1] = nrow > INT_MAX ? INT_MIN : -(int) nrow;
    Rf_setAttrib(cols, R_RowNamesSymbol, rn);
    Rf_setAttrib(cols, R_ClassSymbol, Rf_mkString("data.frame"));
    UNPROTECT(3);
    return cols;
}

/* ---- maps ------------------------------------------------------------------------ */

/* The index of the earliest second occurrence of a name, or -1. R caches
 * CHARSXPs, so equal UTF-8 names are the same pointer. The pointers are
 * R's, not the input's, so qsort()'s worst case is not the adversary's to
 * choose. */
typedef struct {
    SEXP s;
    R_xlen_t i;
} zu_named;

static int named_cmp(const void *a, const void *b)
{
    const zu_named *x = (const zu_named *) a, *y = (const zu_named *) b;
    uintptr_t p = (uintptr_t) x->s, q = (uintptr_t) y->s;
    if (p != q)
        return p < q ? -1 : 1;
    return x->i < y->i ? -1 : (x->i > y->i);
}

static R_xlen_t first_duplicate(SEXP names, R_xlen_t n)
{
    if (n < 2)
        return -1;
    zu_named *p = (zu_named *) R_alloc((size_t) n, sizeof(zu_named));
    for (R_xlen_t i = 0; i < n; i++) {
        p[i].s = STRING_ELT(names, i);
        p[i].i = i;
    }
    qsort(p, (size_t) n, sizeof(zu_named), named_cmp);
    R_xlen_t found = -1;
    for (R_xlen_t i = 1; i < n; i++)
        if (p[i].s == p[i - 1].s && (i < 2 || p[i - 1].s != p[i - 2].s)
            && (found < 0 || p[i].i < found))
            found = p[i].i;
    return found;
}

/* ---- keys that convert to one R value (#74) ---------------------------------
 *
 * The walk compares tagged and container keys by their encoding, but the
 * build converts some to plain R values: 1 and 2(h'01') both become 1L,
 * 0("1970-01-01T00:00:00Z") and 1(0) one POSIXct, null and undefined NULL.
 * So a map the walk passed may hold two keys nothing can tell apart
 * (design section 6.5). Two keys are one when they have the same type,
 * length and data -- doubles bit for bit, except that every NaN other than
 * NA is one value, as the walk has it -- and the same class, names, dim,
 * dimnames, levels, tzone and row.names, the attributes the build sets.
 *
 * Each key gets a 64-bit SipHash-1-3 of exactly that, keyed per call, so
 * which keys share a hash is not the input's to choose. Hashes are
 * merge-sorted, O(n log n) on any input, and equal neighbours confirmed by
 * same_key(). A key's subtree may be hashed again by every enclosing map,
 * so the hashes of containers and long vectors are memoised for the whole
 * call (#100): each object is hashed once, and nothing but the memo and
 * the n hashes of the map at hand is held. */

typedef struct {
    uint64_t v0, v1, v2, v3;
} zu_sip;

#define ZU_ROTL(x, r) (((x) << (r)) | ((x) >> (64 - (r))))

static void sip_round(zu_sip *s)
{
    s->v0 += s->v1; s->v1 = ZU_ROTL(s->v1, 13); s->v1 ^= s->v0; s->v0 = ZU_ROTL(s->v0, 32);
    s->v2 += s->v3; s->v3 = ZU_ROTL(s->v3, 16); s->v3 ^= s->v2;
    s->v0 += s->v3; s->v3 = ZU_ROTL(s->v3, 21); s->v3 ^= s->v0;
    s->v2 += s->v1; s->v1 = ZU_ROTL(s->v1, 17); s->v1 ^= s->v2; s->v2 = ZU_ROTL(s->v2, 32);
}

static void sip_init(zu_sip *s, const uint64_t k[2])
{
    s->v0 = k[0] ^ UINT64_C(0x736f6d6570736575);
    s->v1 = k[1] ^ UINT64_C(0x646f72616e646f6d);
    s->v2 = k[0] ^ UINT64_C(0x6c7967656e657261);
    s->v3 = k[1] ^ UINT64_C(0x7465646279746573);
}

static void sip_word(zu_sip *s, uint64_t m)
{
    s->v3 ^= m;
    sip_round(s);
    s->v0 ^= m;
}

/* Bytes as a length, then 8-byte words, the last zero-padded. */
static void sip_bytes(zu_sip *s, const void *data, size_t n)
{
    const uint8_t *p = (const uint8_t *) data;
    sip_word(s, (uint64_t) n);
    for (; n >= 8; p += 8, n -= 8) {
        uint64_t m;
        memcpy(&m, p, 8);
        sip_word(s, m);
    }
    if (n) {
        uint64_t m = 0;
        memcpy(&m, p, n);
        sip_word(s, m);
    }
}

static uint64_t sip_final(zu_sip *s)
{
    s->v2 ^= 0xff;
    sip_round(s);
    sip_round(s);
    sip_round(s);
    return s->v0 ^ s->v1 ^ s->v2 ^ s->v3;
}

/* A double as the comparison sees it: every NaN but NA is one value. */
static uint64_t key_double_bits(double d)
{
    if (ISNAN(d))
        d = R_IsNA(d) ? NA_REAL : R_NaN;
    uint64_t u;
    memcpy(&u, &d, sizeof u);
    return u;
}

static const char *key_utf8(SEXP s)
{
    return Rf_getCharCE(s) == CE_LATIN1 ? Rf_translateCharUTF8(s) : CHAR(s);
}

#define ZU_KEY_ATTRS 7

static SEXP key_attr_symbol(int i)
{
    switch (i) {
    case 0: return R_ClassSymbol;
    case 1: return R_NamesSymbol;
    case 2: return R_DimSymbol;
    case 3: return R_DimNamesSymbol;
    case 4: return R_LevelsSymbol;
    case 5: return Rf_install("tzone");
    default: return R_RowNamesSymbol;
    }
}

/* The memo: an open-addressed table keyed by the object, whose slots hold
 * the objects themselves, so none is collected and its address reused while
 * its hash is remembered. */
static int memoised(SEXP x)
{
    switch (TYPEOF(x)) {
    case VECSXP:
        return 1;
    case STRSXP:
        return XLENGTH(x) > 8 || (XLENGTH(x) == 1 && LENGTH(STRING_ELT(x, 0)) > 64);
    case LGLSXP: case INTSXP: case REALSXP: case CPLXSXP: case RAWSXP:
        return XLENGTH(x) > 8;
    default:
        return 0;
    }
}

static size_t memo_slot(SEXP tab, SEXP x)
{
    size_t mask = (size_t) XLENGTH(tab) - 1;
    uint64_t h = (uint64_t)(uintptr_t) x * UINT64_C(0x9e3779b97f4a7c15);
    size_t i = (size_t)(h >> 20) & mask;
    while (VECTOR_ELT(tab, (R_xlen_t) i) != R_NilValue && VECTOR_ELT(tab, (R_xlen_t) i) != x)
        i = (i + 1) & mask;
    return i;
}

static int memo_get(zu_builder *b, SEXP x, uint64_t *h)
{
    SEXP tab = VECTOR_ELT(b->memo, 0);
    if (tab == R_NilValue)
        return 0;
    size_t i = memo_slot(tab, x);
    if (VECTOR_ELT(tab, (R_xlen_t) i) != x)
        return 0;
    memcpy(h, RAW(VECTOR_ELT(b->memo, 1)) + 8 * i, 8);
    return 1;
}

static void memo_put(zu_builder *b, SEXP x, uint64_t h)
{
    SEXP tab = VECTOR_ELT(b->memo, 0);
    size_t cap = tab == R_NilValue ? 0 : (size_t) XLENGTH(tab);
    if (2 * (b->memo_n + 1) > cap) {
        size_t ncap = cap ? 2 * cap : 256;
        SEXP ntab = PROTECT(Rf_allocVector(VECSXP, (R_xlen_t) ncap));
        SEXP nh = PROTECT(Rf_allocVector(RAWSXP, (R_xlen_t)(8 * ncap)));
        for (size_t i = 0; i < cap; i++) {
            SEXP y = VECTOR_ELT(tab, (R_xlen_t) i);
            if (y == R_NilValue)
                continue;
            size_t j = memo_slot(ntab, y);
            SET_VECTOR_ELT(ntab, (R_xlen_t) j, y);
            memcpy(RAW(nh) + 8 * j, RAW(VECTOR_ELT(b->memo, 1)) + 8 * i, 8);
        }
        SET_VECTOR_ELT(b->memo, 0, ntab);
        SET_VECTOR_ELT(b->memo, 1, nh);
        UNPROTECT(2);
        tab = ntab;
    }
    size_t i = memo_slot(tab, x);
    SET_VECTOR_ELT(tab, (R_xlen_t) i, x);
    memcpy(RAW(VECTOR_ELT(b->memo, 1)) + 8 * i, &h, 8);
    b->memo_n++;
}

/* An attribute value is not memoised itself: getAttrib() may make a new
 * one each time (compact row names), which the memo would keep alive. */
static uint64_t key_hash(zu_builder *b, SEXP x, int memo)
{
    uint64_t h;
    memo = memo && memoised(x);
    if (memo && memo_get(b, x, &h))
        return h;
    zu_sip s;
    sip_init(&s, b->seed);
    int type = TYPEOF(x);
    sip_word(&s, (uint64_t) type);
    R_xlen_t n = 0;
    switch (type) {
    case LGLSXP: case INTSXP: case REALSXP: case CPLXSXP: case RAWSXP:
    case STRSXP: case VECSXP:
        n = XLENGTH(x);
        sip_word(&s, (uint64_t) n);
        break;
    case NILSXP:
        return sip_final(&s);
    default:    /* a closure or environment from a tag handler: by identity */
        sip_word(&s, (uint64_t)(uintptr_t) x);
        return sip_final(&s);
    }
    switch (type) {
    case LGLSXP: sip_bytes(&s, LOGICAL(x), (size_t) n * sizeof(int)); break;
    case INTSXP: sip_bytes(&s, INTEGER(x), (size_t) n * sizeof(int)); break;
    case RAWSXP: sip_bytes(&s, RAW(x), (size_t) n); break;
    case REALSXP:
        for (R_xlen_t i = 0; i < n; i++)
            sip_word(&s, key_double_bits(REAL(x)[i]));
        break;
    case CPLXSXP:
        for (R_xlen_t i = 0; i < n; i++) {
            sip_word(&s, key_double_bits(COMPLEX(x)[i].r));
            sip_word(&s, key_double_bits(COMPLEX(x)[i].i));
        }
        break;
    case STRSXP:
        for (R_xlen_t i = 0; i < n; i++) {
            SEXP c = STRING_ELT(x, i);
            if (c == NA_STRING) {
                sip_word(&s, UINT64_MAX);
            } else {
                const char *u = key_utf8(c);
                sip_bytes(&s, u, strlen(u));
            }
        }
        break;
    case VECSXP:
        for (R_xlen_t i = 0; i < n; i++)
            sip_word(&s, key_hash(b, VECTOR_ELT(x, i), 1));
        break;
    }
    for (int i = 0; i < ZU_KEY_ATTRS; i++) {
        SEXP a = PROTECT(Rf_getAttrib(x, key_attr_symbol(i)));
        if (a != R_NilValue) {
            sip_word(&s, (uint64_t) i + 1);
            sip_word(&s, key_hash(b, a, 0));
        }
        UNPROTECT(1);
    }
    h = sip_final(&s);
    if (memo)
        memo_put(b, x, h);
    return h;
}

/* Whether x and y are one key, as key_hash() sees them. */
static int same_key(SEXP x, SEXP y)
{
    if (x == y)
        return 1;
    int type = TYPEOF(x);
    if (type != TYPEOF(y))
        return 0;
    R_xlen_t n = 0;
    switch (type) {
    case LGLSXP: case INTSXP: case REALSXP: case CPLXSXP: case RAWSXP:
    case STRSXP: case VECSXP:
        n = XLENGTH(x);
        if (n != XLENGTH(y))
            return 0;
        break;
    case NILSXP:
        return 1;
    default:
        return 0;       /* by identity, as hashed */
    }
    switch (type) {
    case LGLSXP:
        if (n && memcmp(LOGICAL(x), LOGICAL(y), (size_t) n * sizeof(int)))
            return 0;
        break;
    case INTSXP:
        if (n && memcmp(INTEGER(x), INTEGER(y), (size_t) n * sizeof(int)))
            return 0;
        break;
    case RAWSXP:
        if (n && memcmp(RAW(x), RAW(y), (size_t) n))
            return 0;
        break;
    case REALSXP:
        for (R_xlen_t i = 0; i < n; i++)
            if (key_double_bits(REAL(x)[i]) != key_double_bits(REAL(y)[i]))
                return 0;
        break;
    case CPLXSXP:
        for (R_xlen_t i = 0; i < n; i++)
            if (key_double_bits(COMPLEX(x)[i].r) != key_double_bits(COMPLEX(y)[i].r)
                || key_double_bits(COMPLEX(x)[i].i) != key_double_bits(COMPLEX(y)[i].i))
                return 0;
        break;
    case STRSXP:
        for (R_xlen_t i = 0; i < n; i++) {
            SEXP c = STRING_ELT(x, i), d = STRING_ELT(y, i);
            if (c == d)
                continue;
            if (c == NA_STRING || d == NA_STRING || strcmp(key_utf8(c), key_utf8(d)))
                return 0;
        }
        break;
    case VECSXP:
        for (R_xlen_t i = 0; i < n; i++)
            if (!same_key(VECTOR_ELT(x, i), VECTOR_ELT(y, i)))
                return 0;
        break;
    }
    for (int i = 0; i < ZU_KEY_ATTRS; i++) {
        SEXP sym = key_attr_symbol(i);
        SEXP a = PROTECT(Rf_getAttrib(x, sym));
        SEXP c = PROTECT(Rf_getAttrib(y, sym));
        int same = same_key(a, c);
        UNPROTECT(2);
        if (!same)
            return 0;
    }
    return 1;
}

typedef struct {
    uint64_t h;
    R_xlen_t index;
} zu_keyhash;

static int keyhash_less(const zu_keyhash *a, const zu_keyhash *b)
{
    return a->h != b->h ? a->h < b->h : a->index < b->index;
}

/* Bottom-up merge sort, as the walk's sort_keys(): no input is quadratic. */
static void keyhash_sort(zu_keyhash *a, R_xlen_t n)
{
    zu_keyhash *tmp = (zu_keyhash *) R_alloc((size_t) n, sizeof(zu_keyhash));
    zu_keyhash *src = a, *dst = tmp;
    for (R_xlen_t width = 1; width < n; width *= 2) {
        for (R_xlen_t lo = 0; lo < n; lo += 2 * width) {
            R_xlen_t mid = lo + width < n ? lo + width : n;
            R_xlen_t hi = lo + 2 * width < n ? lo + 2 * width : n;
            R_xlen_t i = lo, j = mid, k = lo;
            while (i < mid && j < hi)
                dst[k++] = keyhash_less(&src[j], &src[i]) ? src[j++] : src[i++];
            while (i < mid)
                dst[k++] = src[i++];
            while (j < hi)
                dst[k++] = src[j++];
        }
        zu_keyhash *t = src; src = dst; dst = t;
    }
    if (src != a)
        memcpy(a, src, (size_t) n * sizeof(zu_keyhash));
}

/* The index of the earliest second occurrence of a key, or -1. Keys that
 * are text were checked by the walk, but are included: a converted key may
 * equal one. Scratch is released before returning. */
static R_xlen_t converted_collision(zu_builder *b, SEXP keys, R_xlen_t n)
{
    const void *vmax = vmaxget();
    zu_keyhash *kh = (zu_keyhash *) R_alloc((size_t) n, sizeof(zu_keyhash));
    for (R_xlen_t i = 0; i < n; i++) {
        kh[i].h = key_hash(b, VECTOR_ELT(keys, i), 1);
        kh[i].index = i;
    }
    keyhash_sort(kh, n);
    R_xlen_t found = -1;
    for (R_xlen_t s = 0; s < n;) {
        R_xlen_t e = s + 1;
        while (e < n && kh[e].h == kh[s].h)
            e++;
        /* A run is in input order, so the first key equal to one before it
         * is the run's earliest second occurrence. Keys in a run are equal
         * but for a hash collision, which the input cannot aim at, so the
         * scan stops at once. */
        for (R_xlen_t j = s + 1; j < e; j++) {
            R_xlen_t i = s;
            while (i < j && !same_key(VECTOR_ELT(keys, kh[i].index), VECTOR_ELT(keys, kh[j].index)))
                i++;
            if (i < j) {
                if (found < 0 || kh[j].index < found)
                    found = kh[j].index;
                break;
            }
        }
        s = e;
    }
    vmaxset(vmax);
    return found;
}

/* Where the map at `map` (positioned on it) has its key number i: found
 * again only when a fault needs it, so no map keeps its key offsets. */
static const uint8_t *key_offset(zu_builder *b, const CborValue *map, R_xlen_t i)
{
    CborValue m = *map, child;
    const uint8_t *at = cbor_value_get_next_byte(&m);
    CborError err = cbor_value_enter_container(&m, &child);
    /* TinyCBOR reads a tag as an item of its own: skip it with its content. */
    for (R_xlen_t k = 0; !err && k < 2 * i; k++) {
        if (cbor_value_is_tag(&child))
            err = cbor_value_skip_tag(&child);
        if (!err)
            err = cbor_value_advance(&child);
    }
    if (err)
        internal(b, err, at);
    return cbor_value_get_next_byte(&child);
}

static SEXP make_map(SEXP keys, SEXP values)
{
    const char *names[] = {"keys", "values", ""};
    SEXP out = PROTECT(Rf_mkNamed(VECSXP, names));
    SET_VECTOR_ELT(out, 0, keys);
    SET_VECTOR_ELT(out, 1, values);
    Rf_setAttrib(out, R_ClassSymbol, Rf_mkString("cbor_map"));
    UNPROTECT(1);
    return out;
}

static SEXP build_map(zu_builder *b, CborValue *it, int *kind)
{
    const CborValue map = *it;
    const uint8_t *at = cbor_value_get_next_byte(it);
    R_xlen_t n = (R_xlen_t) next_count(b, at);
    SEXP values = PROTECT(Rf_allocVector(VECSXP, n));
    SEXP names = PROTECT(Rf_allocVector(STRSXP, n));
    /* The keys as R values, needed only for a cbor_map: built the first time
     * a key is not plain text (or always, under map_keys = "map"). Plain
     * text keys, the common case, go straight into names. */
    SEXP keys = R_NilValue;
    PROTECT_INDEX keys_ix;
    PROTECT_WITH_INDEX(keys, &keys_ix);
    int faithful = b->map_keys != KEYS_MAP;
    int all_text = 1;           /* no key was stringified */
    /* A key that may equal another once built (#74): one the walk compared
     * by its encoding (a tag or a container), one that converts to a value
     * another kind of key also gives (null and undefined are both NULL), or
     * an integer that became a double. Only then is the map checked. */
    int may_collide = 0;
    int *value_kinds = b->data_frame ? (int *) R_alloc((size_t) n + 1, sizeof(int)) : NULL;
    CborValue child;
    int key_kind, value_kind;
    CborError err = cbor_value_enter_container(it, &child);
    if (err)
        internal(b, err, at);
    for (R_xlen_t i = 0; i < n; i++) {
        const uint8_t *key_start = cbor_value_get_next_byte(&child);
        if (keys == R_NilValue && b->map_keys != KEYS_MAP && cbor_value_is_text_string(&child)) {
            size_t len;
            if (++b->items % ZU_INTERRUPT_EVERY == 0)
                R_CheckUserInterrupt();
            const char *s = read_text(b, &child, &len);
            SET_STRING_ELT(names, i, zu_mkchar(b, s, len, key_start));
            if (len == 0)
                faithful = 0;       /* R reads "" as no name */
        } else {
            if (keys == R_NilValue) {
                keys = Rf_allocVector(VECSXP, n);
                REPROTECT(keys, keys_ix);
                for (R_xlen_t k = 0; k < i; k++)
                    SET_VECTOR_ELT(keys, k, Rf_ScalarString(STRING_ELT(names, k)));
            }
            CborValue key_at = child;
            CborType key_type = cbor_value_get_type(&child);
            SEXP key = build(b, &child, &key_kind);
            SET_VECTOR_ELT(keys, i, key);
            switch (key_type) {
            case CborTextStringType: case CborByteStringType: case CborBooleanType:
            case CborSimpleType: case CborHalfFloatType: case CborFloatType: case CborDoubleType:
                break;      /* one to one with what the walk compared */
            case CborIntegerType:
                if (TYPEOF(key) == REALSXP)
                    may_collide = 1;
                break;
            default:
                may_collide = 1;
            }
            if (key_kind == K_STR) {
                SET_STRING_ELT(names, i, STRING_ELT(key, 0));
                if (LENGTH(STRING_ELT(key, 0)) == 0)
                    faithful = 0;
            } else if (b->map_keys == KEYS_STRING) {
                size_t len;
                const char *d = zu_diagnose_item(&key_at, &len);
                SET_STRING_ELT(names, i, zu_mkchar(b, d, len, key_start));
                all_text = 0;
            } else {
                faithful = 0;
            }
        }
        SET_VECTOR_ELT(values, i, build(b, &child, &value_kind));
        if (value_kinds)
            value_kinds[i] = value_kind;
    }
    err = cbor_value_leave_container(it, &child);
    if (err)
        internal(b, err, at);
    *kind = K_OTHER;

    if (b->map_keys == KEYS_STRING) {
        /* Stringifying may make distinct keys equal: "1" and 1 both become
         * the name "1". That is refused whatever duplicate_keys says, since
         * a named list cannot say which entry was which (design 6.4). */
        R_xlen_t dup = first_duplicate(names, n);
        if (dup >= 0)
            fail_build(b, ZU_ERR_KEY_COLLISION, "once keys are stringified", key_offset(b, &map, dup));
    } else if (faithful && (b->duplicate_keys || may_collide)) {
        /* Text keys the walk did not compare as text, such as 55799("a"),
         * may repeat a name (#99): a cbor_map under duplicate_keys = TRUE,
         * refused otherwise, never a list with repeated names. */
        R_xlen_t dup = first_duplicate(names, n);
        if (dup >= 0) {
            if (!b->duplicate_keys)
                fail_build(b, ZU_ERR_KEY_COLLISION, "once keys are converted to R values",
                           key_offset(b, &map, dup));
            faithful = 0;
        }
    }

    SEXP out;
    if (faithful || b->map_keys == KEYS_STRING) {
        Rf_setAttrib(values, R_NamesSymbol, names);
        out = values;
        /* A row has unique, non-empty text keys (design section 6.10):
         * under "string", an empty key leaves faithful unset. */
        if (value_kinds && all_text && faithful) {
            *kind = K_ROW;
            b->row_kinds = value_kinds;
        }
    } else {
        if (keys == R_NilValue) {       /* every key was text, but not faithful */
            keys = Rf_allocVector(VECSXP, n);
            REPROTECT(keys, keys_ix);
            for (R_xlen_t k = 0; k < n; k++)
                SET_VECTOR_ELT(keys, k, Rf_ScalarString(STRING_ELT(names, k)));
        }
        if (!b->duplicate_keys && may_collide && n > 1) {
            R_xlen_t dup = converted_collision(b, keys, n);
            if (dup >= 0)
                fail_build(b, ZU_ERR_KEY_COLLISION, "once keys are converted to R values",
                           key_offset(b, &map, dup));
        }
        out = make_map(keys, values);
    }
    UNPROTECT(3);
    return out;
}

/* ---- dispatch ---------------------------------------------------------------------- */

static SEXP build(zu_builder *b, CborValue *it, int *kind)
{
    const uint8_t *at = cbor_value_get_next_byte(it);
    if (++b->items % ZU_INTERRUPT_EVERY == 0)
        R_CheckUserInterrupt();

    switch (cbor_value_get_type(it)) {
    case CborArrayType:
        return build_array(b, it, kind);
    case CborMapType:
        return build_map(b, it, kind);
    case CborTagType:
        return build_tag(b, it, kind);
    case CborTextStringType: {
        size_t n;
        const char *s = read_text(b, it, &n);
        SEXP out = PROTECT(Rf_allocVector(STRSXP, 1));
        SET_STRING_ELT(out, 0, zu_mkchar(b, s, n, at));
        *kind = K_STR;
        UNPROTECT(1);
        return out;
    }
    case CborByteStringType:
        *kind = K_OTHER;
        return read_bytes(b, it);
    case CborIntegerType: {
        uint64_t raw;
        cbor_value_get_raw_integer(it, &raw);
        int negative = cbor_value_is_negative_integer(it);
        advance(b, it, at);
        return integer_value(b, raw, negative, kind, at);
    }
    case CborHalfFloatType:
    case CborFloatType:
    case CborDoubleType: {
        double d = read_float(it);
        advance(b, it, at);
        *kind = K_FLOAT;
        return Rf_ScalarReal(d);
    }
    case CborBooleanType: {
        bool v;
        cbor_value_get_boolean(it, &v);
        advance(b, it, at);
        *kind = K_LGL;
        return Rf_ScalarLogical(v);
    }
    case CborNullType:
    case CborUndefinedType:
        advance(b, it, at);
        *kind = K_NULL;
        return R_NilValue;
    case CborSimpleType: {
        uint8_t v;
        cbor_value_get_simple_type(it, &v);
        advance(b, it, at);
        SEXP out = PROTECT(Rf_ScalarInteger(v));
        Rf_setAttrib(out, R_ClassSymbol, Rf_mkString("cbor_simple"));
        *kind = K_OTHER;
        UNPROTECT(1);
        return out;
    }
    default:
        internal(b, CborErrorUnknownType, at);
        return R_NilValue;
    }
}

/* ---- entry point ------------------------------------------------------------------- */

/* The converted-key hash's key: different on every call and every run, so
 * that the input cannot know which keys share a hash. Not secret against
 * a local attacker, which is not the threat (design section 6.5). */
static uint64_t splitmix(uint64_t *x)
{
    uint64_t z = (*x += UINT64_C(0x9e3779b97f4a7c15));
    z = (z ^ (z >> 30)) * UINT64_C(0xbf58476d1ce4e5b9);
    z = (z ^ (z >> 27)) * UINT64_C(0x94d049bb133111eb);
    return z ^ (z >> 31);
}

static void zu_seed(zu_builder *b, SEXP x)
{
    uint64_t z = (uint64_t) time(NULL) ^ ((uint64_t) clock() << 32)
        ^ (uint64_t)(uintptr_t) b ^ ((uint64_t)(uintptr_t) RAW(x) << 7);
    b->seed[0] = splitmix(&z);
    b->seed[1] = splitmix(&z);
}

typedef struct {
    zu_builder *b;
    const uint8_t *buf;
    size_t len, n, built, pos;
    SEXP items;
} zu_items;

static SEXP build_items(void *data)
{
    zu_items *st = (zu_items *) data;
    for (; st->built < st->n; st->built++) {
        CborParser parser;
        CborValue it;
        int kind;
        cbor_parser_init(st->buf + st->pos, st->len - st->pos, 0, &parser, &it);
        SET_VECTOR_ELT(st->items, (R_xlen_t) st->built, build(st->b, &it, &kind));
        st->pos = (size_t)(cbor_value_get_next_byte(&it) - st->buf);
    }
    return R_NilValue;
}

static SEXP stream_error(SEXP cond, void *data)
{
    (void) data;
    return cond;
}

/* opts: mode (0 one item, 1 a sequence, 2 a prefix, 3 a stream: the
 * complete items a sequence read so far starts with), deterministic,
 * duplicate_keys, max_depth, simplify, map_keys, tags, big_integers,
 * data_frame (integer codes, validated in R); max_items is
 * c(max_items, max_cells). handlers
 * are the caller's tag handlers, or NULL.
 * Returns list(fault, value, consumed, condition): a check-phase fault is
 * returned for R to raise with the user's call; a build-phase one is raised
 * from here, except in stream mode. There the items built before it are
 * returned with it, and consumed is where the item it is in starts; any
 * other error while building (a tag handler's) is returned likewise as the
 * condition, for R to signal again once `each` has seen those items. */
SEXP zucbor_decode(SEXP x, SEXP opts, SEXP max_items, SEXP call, SEXP handlers)
{
    if (TYPEOF(x) != RAWSXP || TYPEOF(opts) != INTSXP || XLENGTH(opts) != 9
        || TYPEOF(max_items) != REALSXP || XLENGTH(max_items) != 2)
        Rf_error("zucbor_decode: arguments must be validated in R");
    /* handlers: NULL, or list(tags, functions, namespace), from R. */
    if (handlers != R_NilValue
        && (TYPEOF(handlers) != VECSXP || XLENGTH(handlers) != 3
            || TYPEOF(VECTOR_ELT(handlers, 0)) != REALSXP
            || TYPEOF(VECTOR_ELT(handlers, 1)) != VECSXP
            || XLENGTH(VECTOR_ELT(handlers, 0)) != XLENGTH(VECTOR_ELT(handlers, 1))
            || TYPEOF(VECTOR_ELT(handlers, 2)) != ENVSXP))
        Rf_error("zucbor_decode: arguments must be validated in R");
    const int *o = INTEGER(opts);
    zu_check_opts opt;
    if (o[0] < 0 || o[0] > 3)
        Rf_error("zucbor_decode: arguments must be validated in R");
    opt.sequence = o[0] == 1 || o[0] == 3;
    opt.prefix = o[0] == 2;
    opt.stream = o[0] == 3;
    opt.deterministic = o[1];
    opt.duplicate_keys = o[2];
    opt.max_depth = o[3];
    double mi = REAL(max_items)[0], mc = REAL(max_items)[1];
    if (opt.max_depth < 1 || opt.max_depth > ZU_MAX_DEPTH_CAP || ISNAN(mi) || mi < 1
        || ISNAN(mc) || mc < 1)
        Rf_error("zucbor_decode: limits must be validated in R");
    opt.max_items = R_FINITE(mi) ? (uint64_t) mi : UINT64_MAX;

    const uint8_t *buf = RAW(x);
    size_t len = (size_t) XLENGTH(x);
    zu_plan plan;
    zu_fault fault;
    SEXP out = PROTECT(Rf_allocVector(VECSXP, 4));
    if (zu_check(buf, len, &opt, &plan, &fault)) {
        SET_VECTOR_ELT(out, 0, zu_fault_sexp(&fault));
        UNPROTECT(1);
        return out;
    }

    zu_builder b;
    memset(&b, 0, sizeof b);
    b.buf = buf;
    b.plan = &plan;
    b.duplicate_keys = opt.duplicate_keys;
    b.simplify = o[4];
    b.map_keys = o[5];
    b.tags = o[6];
    b.big_integers = o[7];
    b.data_frame = o[8];
    b.max_cells = mc;
    b.call = call;
    b.out = out;
    b.stream = opt.stream;
    b.memo = PROTECT(Rf_allocVector(VECSXP, 2));
    zu_seed(&b, x);
    if (handlers != R_NilValue) {
        b.handler_tags = REAL(VECTOR_ELT(handlers, 0));
        b.n_handlers = XLENGTH(VECTOR_ELT(handlers, 0));
        b.handlers = VECTOR_ELT(handlers, 1);
        b.ns = VECTOR_ELT(handlers, 2);
    }

    if (!opt.sequence) {
        CborParser parser;
        CborValue it;
        int kind;
        cbor_parser_init(buf, len, 0, &parser, &it);
        SET_VECTOR_ELT(out, 1, build(&b, &it, &kind));
        SET_VECTOR_ELT(out, 2, Rf_ScalarReal((double) plan.consumed));
    } else {
        zu_items st = {&b, buf, len, plan.n_items, 0, 0, R_NilValue};
        SEXP items = PROTECT(Rf_allocVector(VECSXP, (R_xlen_t) plan.n_items));
        SET_VECTOR_ELT(out, 1, items);
        st.items = items;
        if (opt.stream) {
            SEXP cond = PROTECT(R_tryCatchError(build_items, &st, stream_error, &b));
            if (cond != R_NilValue) {
                /* Only the items before the one that failed. */
                SEXP done = PROTECT(Rf_allocVector(VECSXP, (R_xlen_t) st.built));
                for (size_t i = 0; i < st.built; i++)
                    SET_VECTOR_ELT(done, (R_xlen_t) i, VECTOR_ELT(items, (R_xlen_t) i));
                SET_VECTOR_ELT(out, 1, done);
                SET_VECTOR_ELT(out, 2, Rf_ScalarReal((double) st.pos));
                if (VECTOR_ELT(out, 0) == R_NilValue)
                    SET_VECTOR_ELT(out, 3, cond);
                UNPROTECT(5);
                return out;
            }
            UNPROTECT(1);
        } else {
            build_items(&st);
        }
        SET_VECTOR_ELT(out, 2, Rf_ScalarReal((double) plan.consumed));
        UNPROTECT(1);
    }
    UNPROTECT(2);
    return out;
}
