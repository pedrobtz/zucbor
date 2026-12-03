#include <R_ext/Rdynload.h>
#include <R_ext/Visibility.h>

#include "zucbor.h"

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
    {NULL, NULL, 0}
};

void attribute_visible R_init_zucbor(DllInfo *dll)
{
    R_registerRoutines(dll, NULL, CallEntries, NULL, NULL);
    R_useDynamicSymbols(dll, FALSE);
    R_forceSymbols(dll, TRUE);
}
