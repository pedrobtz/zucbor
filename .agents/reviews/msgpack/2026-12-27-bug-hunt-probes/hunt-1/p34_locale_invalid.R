source("<W>/hunt-1/common.R")
cat("locale:", Sys.getlocale("LC_CTYPE"), "\n")
x <- rawToChar(as.raw(c(0x63, 0xe9)))   # not UTF-8, no mark
show("unmarked invalid byte e9", msgpack_encode(x))
y <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))   # UTF-8 bytes of "café", no mark
b <- msgpack_encode(list(name = y)); show("list(name = <unmarked café>)", b); show("  decoded back", msgpack_decode(b)); show("  identical to input", identical(msgpack_decode(b)$name, y))
show("  nchar on wire vs input bytes", c(wire = length(b) - 7L, input = length(charToRaw(y))))
