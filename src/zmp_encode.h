#ifndef ZMP_ENCODE_H
#define ZMP_ENCODE_H

/* The encoder's state and the pieces later stages build on (timestamps,
 * as_msgpack(), data frames). */

#include <zubin/buf.h>

#include "zmp.h"

typedef struct {
    zb_buf *out;
    int max_depth;
    int auto_unbox;
    int floats_shortest;    /* floats = "shortest" */
    int native_utf8;        /* the session's native encoding is UTF-8 */
    size_t items;           /* items written or sorted, for the interrupt check */
    SEXP call;
    SEXP ns;                /* the namespace, where as_msgpack() is called from */
} zmp_encoder;

void zmp_fail_encode(zmp_encoder *e, const char *status, const char *detail);
void zmp_put(zmp_encoder *e, const void *p, size_t n);
void zmp_put_byte(zmp_encoder *e, uint8_t b);
void zmp_put_int(zmp_encoder *e, int negative, uint64_t raw);
void zmp_put_double(zmp_encoder *e, double d);
void zmp_put_str(zmp_encoder *e, SEXP s);
void zmp_put_ext(zmp_encoder *e, int type, const uint8_t *p, size_t n, int depth);
void zmp_put_array_head(zmp_encoder *e, R_xlen_t n);
void zmp_put_map(zmp_encoder *e, SEXP keys, SEXP names, SEXP values, R_xlen_t n, int depth);
void zmp_check_depth(zmp_encoder *e, int depth);
int zmp_is_class(SEXP x, const char *cls);
void zmp_encode_value(zmp_encoder *e, SEXP x, int depth);
void zmp_encode_converted(zmp_encoder *e, SEXP x, int depth);
void zmp_encode_element(zmp_encoder *e, SEXP x, R_xlen_t i, int depth);

/* zmp_ext.c (Stage 4) and the data-frame encoder (Stage 6). */
void zmp_put_time(zmp_encoder *e, SEXP x, double v, int depth);
int zmp_timestamp_ok(const uint8_t *p, size_t n);
SEXP zmp_convert(zmp_encoder *e, SEXP x, int *converted);
int zmp_convert_hook(zmp_encoder *e, SEXP x, int depth);
void zmp_encode_data_frame(zmp_encoder *e, SEXP x, int depth);

#endif
