source("common.R")
cat("locale:", Sys.getlocale("LC_CTYPE"), " utf8:", l10n_info()$`UTF-8`, " latin1:", l10n_info()$`Latin-1`, "\n")
bad <- rawToChar(as.raw(c(0x61, 0xe9)))          # unmarked, invalid UTF-8, latin1 'aé'
cat("Encoding(bad) =", Encoding(bad), " validUTF8 =", validUTF8(bad), "\n")
show("unmarked a\\xe9", msgpack_encode(bad))
show("unmarked \\xff\\xfe", msgpack_encode(rawToChar(as.raw(c(0xff, 0xfe)))))
l1 <- bad; Encoding(l1) <- "latin1"
show("latin1-marked a\\xe9", msgpack_encode(l1))
u8 <- rawToChar(as.raw(c(0x61, 0xc3, 0xa9))); 
show("unmarked valid utf8 bytes a\\xc3\\xa9", msgpack_encode(u8))
Encoding(u8) <- "UTF-8"
show("utf8-marked a\\xc3\\xa9", msgpack_encode(u8))
bu <- bad; Encoding(bu) <- "UTF-8"
show("utf8-marked invalid a\\xe9", msgpack_encode(bu))
by <- bad; Encoding(by) <- "bytes"
show("bytes-marked", msgpack_encode(by))
show("names: unmarked bad", msgpack_encode(setNames(list(1), bad)))
show("names: latin1 + utf8 same text (dup?)", msgpack_encode(setNames(list(1, 2), c(l1, u8))))
show("names: latin1 vs utf8 order", msgpack_encode(setNames(list(1, 2, 3), c(l1, "zz", "b"))))
show("factor level unmarked bad", msgpack_encode(factor(bad)))
# surrogate / overlong / > U+10FFFF marked UTF-8
mk <- function(...) { s <- rawToChar(as.raw(c(...))); Encoding(s) <- "UTF-8"; s }
show("utf8 surrogate ED A0 80", msgpack_encode(mk(0xed, 0xa0, 0x80)))
show("utf8 overlong C0 80", msgpack_encode(mk(0xc0, 0x80)))
show("utf8 F4 90 80 80", msgpack_encode(mk(0xf4, 0x90, 0x80, 0x80)))
show("utf8 U+10FFFF", msgpack_encode(mk(0xf4, 0x8f, 0xbf, 0xbf)))
show("utf8 truncated E2 82", msgpack_encode(mk(0xe2, 0x82)))
