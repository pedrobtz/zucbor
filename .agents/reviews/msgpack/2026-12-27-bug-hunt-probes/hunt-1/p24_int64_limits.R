source("<W>/hunt-1/common.R")
suppressPackageStartupMessages(library(bit64))
x <- unhex("9291920102" ); cat("input nests 3 deep, 5 items, 5 bytes\n")
i64 <- as.integer64
cat("is.numeric(integer64):", is.numeric(i64(10)), "\n")
for (d in c(2, 3, 10)) { show(sprintf("decode max_depth = integer64(%d)", d), msgpack_decode(x, max_depth = i64(d))); show(sprintf("decode max_depth = %d (double)", d), msgpack_decode(x, max_depth = d)) }
show("validate max_depth = integer64(2)", msgpack_validate(x, max_depth = i64(2))); show("validate max_depth = 2", msgpack_validate(x, max_depth = 2))
show("validate max_depth = integer64(10)", msgpack_validate(x, max_depth = i64(10)))
show("annotate max_depth = integer64(10)", length(msgpack_annotate(x, max_depth = i64(10))))
show("encode max_depth = integer64(1)", msgpack_encode(list(list(1)), max_depth = i64(1))); show("encode max_depth = 1", msgpack_encode(list(list(1)), max_depth = 1)); show("encode max_depth = integer64(5)", msgpack_encode(list(list(1)), max_depth = i64(5)))
for (n in c(4, 5)) { show(sprintf("decode max_items = integer64(%d)", n), msgpack_decode(x, max_items = i64(n))); show(sprintf("decode max_size = integer64(%d)", n), msgpack_decode(x, max_size = i64(n))); show(sprintf("validate max_items = integer64(%d)", n), msgpack_validate(x, max_items = i64(n))) }
show("decode max_cells = integer64(1), df", msgpack_decode(unhex("9281a1610181a16102"), data_frame = TRUE, max_cells = i64(1)))
show("ext type integer64(5)", msgpack_ext(i64(5), raw(1)))
show("bigint(integer64)", msgpack_bigint(i64("9007199254740993"))); show("bigint(integer64(5))", msgpack_bigint(i64(5)))
p <- tempfile(); writeBin(c(x, x), p); show("each max_depth integer64(2)", msgpack_read_seq(p, each = identity, max_depth = i64(2))); show("each max_depth integer64(10)", msgpack_read_seq(p, each = identity, max_depth = i64(10)))
show("read max_size integer64(3)", msgpack_read(p, max_size = i64(3)))
