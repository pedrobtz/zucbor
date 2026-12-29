#include <R_ext/Rdynload.h>
#include <R_ext/Visibility.h>

#include "zucbor.h"
#include "zmp.h"

/* One table for both formats: the CBOR entry points (zucbor_*) and the
 * MessagePack ones that joined from zumsgpack (zmp_*, design section 21).
 * The two prefixes keep the names apart; test-init.R and test-msgpack-init.R
 * hold the table to each list. */
static const R_CallMethodDef CallEntries[] = {
    {"zucbor_build_info",   (DL_FUNC) &zucbor_build_info,   0},
    {"zucbor_status_names", (DL_FUNC) &zucbor_status_names, 0},
    {"zucbor_check",        (DL_FUNC) &zucbor_check,        6},
    {"zucbor_decode",       (DL_FUNC) &zucbor_decode,       5},
    {"zucbor_encode",       (DL_FUNC) &zucbor_encode,       4},
    {"zucbor_half_roundtrip", (DL_FUNC) &zucbor_half_roundtrip, 0},
    {"zucbor_diagnose",     (DL_FUNC) &zucbor_diagnose,     3},
    {"zucbor_annotate",     (DL_FUNC) &zucbor_annotate,     3},
    {"zucbor_format_roundtrip", (DL_FUNC) &zucbor_format_roundtrip, 1},
    {"zmp_build_info",   (DL_FUNC) &zmp_build_info,   0},
    {"zmp_status_names", (DL_FUNC) &zmp_status_names, 0},
    {"zmp_head_table",   (DL_FUNC) &zmp_head_table,   0},
    {"zmp_key_compare_count", (DL_FUNC) &zmp_key_compare_count, 0},
    {"zmp_check_raw",    (DL_FUNC) &zmp_check_raw,    5},
    {"zmp_decode_raw",   (DL_FUNC) &zmp_decode_raw,   5},
    {"zmp_encode_raw",   (DL_FUNC) &zmp_encode_raw,   4},
    {"zmp_annotate_raw", (DL_FUNC) &zmp_annotate_raw, 3},
    {NULL, NULL, 0}
};

/* The one symbol the shared object exports (design section 14, decision 34). */
void attribute_visible R_init_zucbor(DllInfo *dll)
{
    R_registerRoutines(dll, NULL, CallEntries, NULL, NULL);
    R_useDynamicSymbols(dll, FALSE);
    R_forceSymbols(dll, TRUE);
}
