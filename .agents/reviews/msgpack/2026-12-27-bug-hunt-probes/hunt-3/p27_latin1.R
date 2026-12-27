source("common.R")
cat("locale:", Sys.getlocale("LC_CTYPE"), "\n")
l1 <- function(...) { s <- rawToChar(as.raw(c(...))); Encoding(s) <- "latin1"; s }
for (b in c(0x80, 0x81, 0x8d, 0x8f, 0x90, 0x9d, 0x9f, 0xa0, 0xe9, 0xff)) {
  s <- l1(0x61, b)
  cat(sprintf("latin1-marked 'a\\x%02x' -> %-22s  enc2utf8 bytes: %s\n", b, try_enc(msgpack_encode(s)), hex(charToRaw(enc2utf8(s)))))
}
cat("as a name:", try_enc(msgpack_encode(setNames(list(1L), l1(0x6b, 0x81)))), "\n")
cat("two names that differ, \\x81 vs literal '<81>':", try_enc(msgpack_encode(setNames(list(1L, 2L), c(l1(0x6b, 0x81), "k<81>")))), "\n")
