# Run the same calls in a plain and a hostile session and compare everything that is text or bytes.
source("<W>/hunt-1/common.R")
hostile <- identical(commandArgs(TRUE)[1], "hostile")
if (hostile) options(OutDec = ",", scipen = -5, digits = 3, warn = 2, useFancyQuotes = TRUE, width = 30, encoding = "latin1")
out <- character()
rec <- function(label, expr) { v <- tryCatch(expr, error = function(e) paste0("ERROR<", class(e)[1], "> ", conditionMessage(e))); out <<- c(out, paste0("## ", label), if (is.raw(v)) hex(v) else if (is.character(v)) v else capture.output(dput(v))) }
vals <- list(dbl = c(0.5, 1234567.891, 1e-20, 1e15, 1e16, 123456789012345678, 0.1 + 0.2, 100000, 1e5 + 0.5), int = c(100000L, 123456789L), df = data.frame(x = c(0.5, 1e6), s = c("a", "b"), stringsAsFactors = hostile),
  t = .POSIXct(c(1767225600.5, 0.000001), "UTC"), d = as.Date("2026-01-01") + 0:1, big = msgpack_bigint(c(1e15, 2^53, 123456)), map = msgpack_map(list(0.5, 1e6, 100000L, 1e15), list(1, 2, 3, 4)), named = c(a = 1e5, b = 0.1))
for (n in names(vals)) rec(paste("encode", n), msgpack_encode(vals[[n]]))
rec("bigint from numbers", unclass(msgpack_bigint(c(1e15, 2^53, 123456, 100000, 1e5, -1e10))))
b <- msgpack_encode(list(f = c(0.5, 1e6, 1e-7, 123456.789, 1e22, 1/3), i = c(100000L, 1e15, 2^53), s = "x", t = .POSIXct(1767225600.5, "UTC"), big = msgpack_bigint("18446744073709551615"), r = as.raw(1:40), long = strrep("abcdefghij", 5)))
rec("annotate", unclass(msgpack_annotate(b)))
rec("annotate print", capture.output(print(msgpack_annotate(b))))
big <- c(as.raw(0xdd), as.raw(c(0, 1, 0x86, 0xa0)), rep(as.raw(0x01), 100000))    # array32 of 100000 fixints: offsets up to 100004
a <- msgpack_annotate(big); rec("annotate big offsets (head, tail)", c(head(unclass(a), 3), tail(unclass(a), 3)))
rec("decode map_keys=string floats", names(msgpack_decode(msgpack_encode(msgpack_map(list(0.5, 1e6 + 0.5, 1e-7, 123456.789, 1e22 * 1.5, 1/3, 1e15 + 0.5, 100000L, 2^53), as.list(1:9))), map_keys = "string")))
rec("decode values", msgpack_decode(b))
rec("format ext", format(msgpack_ext(100, as.raw(1:20)))); rec("print ext", capture.output(print(msgpack_ext(-100, as.raw(1:3)))))
rec("format map", format(msgpack_map(as.list(1:100000), as.list(1:100000)))); rec("print bigint", capture.output(print(msgpack_bigint(c("1", "100000000000000000000")))))
rec("format bigint", format(msgpack_bigint(c("1", "100000000000000000000"))))
rec("print map", capture.output(print(msgpack_map(list(0.5, 100000L, 1e5, 1e15, 123456.789, "s"), as.list(1:6)))))
rec("info", format(zumsgpack_info())); rec("info print", capture.output(print(zumsgpack_info())))
conds <- list(
  size = tryCatch(msgpack_decode(raw(200000), max_size = 100000), error = identity), size_big = tryCatch(msgpack_decode(raw(2), max_size = 1), error = identity),
  items = tryCatch(msgpack_decode(big, max_items = 100000), error = identity), cells = tryCatch(msgpack_decode(msgpack_encode(data.frame(a = 1:400, b = 1:400)), data_frame = TRUE, max_cells = 100000 / 1000), error = identity),
  depth = tryCatch(msgpack_decode(c(rep(as.raw(0x91), 300), as.raw(1))), error = identity), offset = tryCatch(msgpack_decode(c(big, as.raw(0xc1))), error = identity),
  offset_seq = tryCatch(msgpack_decode_seq(c(big, as.raw(0xc1))), error = identity), arg1 = tryCatch(msgpack_decode(raw(1), max_size = 2^60), error = identity), arg2 = tryCatch(msgpack_decode(raw(1), max_items = -1), error = identity),
  enc_depth = tryCatch(msgpack_encode(list(list(list(1))), max_depth = 2), error = identity), items_1e6 = tryCatch(msgpack_decode(c(as.raw(0xdd), as.raw(c(0, 0x0f, 0x42, 0x40)), rep(as.raw(1), 1e6))), error = identity),
  stream_off = tryCatch(local({ con <- rawConnection(c(big, as.raw(0xc1))); on.exit(close(con)); msgpack_read_seq(con, each = function(v) NULL) }), error = identity))
for (n in names(conds)) rec(paste("condition", n), c(conditionMessage(conds[[n]]), paste("offset:", format(conds[[n]]$offset), "limit_value:", format(conds[[n]]$limit_value))))
p <- tempfile(); writeBin(msgpack_encode_seq(as.list(1:5)), p); rec("read_seq each count", msgpack_read_seq(p, each = function(v) NULL)); rec("prefix consumed", msgpack_decode_prefix(big)$consumed)
writeLines(out, file.path(HUNT, paste0("p15_out_", if (hostile) "hostile" else "plain", "_", if (l10n_info()$`UTF-8`) "utf8" else "c", ".txt")))
cat("wrote", length(out), "lines\n")
