source("common.R")
# H1: build-phase faults in msgpack_read_seq(each =): offset frame of reference.
# Stream: 70000 one-byte objects (fixint 1), then a fixstr holding U+0000.
pad <- as.raw(rep(1L, 70000))
bad_nul <- hx("a2 61 00")
path <- tempfile()
writeBin(c(pad, bad_nul), path)
seen <- 0
r <- show("NUL str after 70000 bytes (2nd block)", msgpack_read_seq(path, each = function(v) seen <<- seen + 1))
cat("each calls:", seen, "\n")
# Reference: the same through msgpack_decode_seq (whole input)
show("same, decode_seq", msgpack_decode_seq(c(pad, bad_nul)))
# Malformed (check-phase) in 2nd block: should be stream offset
writeBin(c(pad, hx("c1")), path)
show("0xc1 after 70000 bytes", msgpack_read_seq(path, each = function(v) NULL))
# big integer error
writeBin(c(pad, hx("cf ff ff ff ff ff ff ff ff")), path)
show("bigint error after 70000", msgpack_read_seq(path, each = function(v) NULL, big_integers = "error"))
show("same, decode_seq", msgpack_decode_seq(c(pad, hx("cf ff ff ff ff ff ff ff ff")), big_integers = "error"))
# key collision
writeBin(c(pad, hx("82 01 01 a1 31 02")), path)
show("key collision after 70000", msgpack_read_seq(path, each = function(v) NULL, map_keys = "string"))
show("same, decode_seq", msgpack_decode_seq(c(pad, hx("82 01 01 a1 31 02")), map_keys = "string"))
# cell limit
writeBin(c(pad, hx("92 81 a1 61 01 81 a1 62 02")), path)
show("cell limit after 70000", msgpack_read_seq(path, each = function(v) NULL, data_frame = TRUE, max_cells = 3))
show("same, decode_seq", msgpack_decode_seq(c(pad, hx("92 81 a1 61 01 81 a1 62 02")), data_frame = TRUE, max_cells = 3))
