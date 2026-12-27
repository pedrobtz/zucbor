source("<W>/hunt-1/common.R")
cat("== as_msgpack ==\n")
reg <- function(cls, f) registerS3method("as_msgpack", cls, f, envir = asNamespace("zumsgpack"))
reg("same", function(x, ...) x); enc("method returns x itself", structure(list(a = 1), class = "same"))
reg("sameclass", function(x, ...) { x$extra <- 2; x }); enc("method returns modified obj of same class", structure(list(a = 1), class = "sameclass"))
reg("chainA", function(x, ...) structure(list(v = unclass(x)$v), class = "chainB")); reg("chainB", function(x, ...) "B was converted")
enc("A -> B (B has a method; result not converted again)", structure(list(v = 1), class = "chainA"))
reg("wrap", function(x, ...) list(inner = structure(list(v = 1), class = "chainB"))); enc("method result's elements are converted", structure(list(), class = "wrap"))
reg("loop", function(x, ...) list(structure(list(), class = "loop"))); enc("method returning list(self-class) -> depth limit", structure(list(), class = "loop"))
reg("err", function(x, ...) stop("method failed")); r <- tryCatch(msgpack_encode(structure(1, class = "err")), error = function(e) e); cat("method error propagates unchanged:", class(r)[1], "|", conditionMessage(r), "| call:", deparse(conditionCall(r))[1], "\n")
reg("toext", function(x, ...) msgpack_ext(7, as.raw(unclass(x)))); enc("-> ext", structure(1:3, class = "toext")); enc("list of -> ext", list(structure(1L, class = "toext"), structure(2L, class = "toext")))
reg("tonull", function(x, ...) NULL); enc("-> NULL", structure(1, class = "tonull")); enc("list(a = ->NULL)", list(a = structure(1, class = "tonull")))
reg("todate", function(x, ...) as.Date("2026-01-01")); enc("-> Date (known class)", structure(1, class = "todate"))
reg("todf", function(x, ...) data.frame(a = 1:2)); enc("-> data.frame", structure(1, class = "todf"))
reg("tofun", function(x, ...) sum); enc("-> function", structure(1, class = "tofun"))
enc("I() alone on list", I(list(a = 1))); enc("AsIs + unknown class w/o method", structure(5, class = c("AsIs", "nomethod")));
enc("unknown class on list w/o method", structure(list(a = 1, b = "x"), class = "nomethod")); enc("unknown class atomic len 1", structure(5L, class = "nomethod")); enc("unknown class atomic with attr", structure(1:2, class = "nomethod", units = "cm"))
enc("subclass of data.frame with method ignored?", { reg("mydf", function(x, ...) "MYDF"); structure(data.frame(a = 1), class = c("mydf", "data.frame")) })
enc("subclass of POSIXct with method ignored?", { reg("myct", function(x, ...) "MYCT"); structure(1, class = c("myct", "POSIXct", "POSIXt")) })
enc("as key of msgpack_map", msgpack_map(list(structure(1:3, class = "toext")), list(1L)))
enc("S4 object", methods::new("numeric_version")); enc("S4 object w/ method?", { methods::setClass("S4pt", representation(x = "numeric")); reg("S4pt", function(x, ...) x@x); methods::new("S4pt", x = 3) })
enc("R5/env-based", tryCatch(methods::setRefClass("RC", fields = list(a = "numeric"))$new(a = 1), error = function(e) NULL))
ncalls <- 0; reg("count", function(x, ...) { ncalls <<- ncalls + 1; "c" }); invisible(tryCatch(msgpack_encode(msgpack_map(list(structure(1, class = "count"), structure(2, class = "count")), list(1, 2))), error = function(e) NULL)); cat("method calls for 2 keys (dup detected?):", ncalls, "\n")
enc("two keys convert to the same thing", msgpack_map(list(structure(1, class = "count"), structure(2, class = "count")), list(1, 2)))
cat("== max_depth: encode output decodes at the same max_depth ==\n")
nest <- function(n, leaf = 1L) Reduce(function(acc, i) list(acc), seq_len(n), leaf)
for (case in list(list("list nest 3", nest(3)), list("named nest", list(a = list(b = list(c = 1)))), list("ext leaf", nest(2, msgpack_ext(5, raw(1)))), list("POSIXct leaf", nest(2, .POSIXct(1, "UTC"))), list("Date vector", nest(1, as.Date(1:2))), list("df", data.frame(a = 1:2)), list("df w/ POSIXct", data.frame(t = .POSIXct(1:2, "UTC"))), list("df list col", { d <- data.frame(i = 1:2); d$l <- list(1:2, list(3)); d }), list("map key nested", msgpack_map(list(list(list(1L))), list(1L))), list("map key ext", msgpack_map(list(msgpack_ext(1, raw(1))), list(1L))), list("int vector", 1:3), list("scalar", 1L), list("named atomic", c(a = 1)), list("POSIXct named vec", c(a = .POSIXct(1, "UTC"))), list("factor vec", factor(c("a", "b"))))) {
  x <- case[[2]]; ok <- vapply(1:8, function(d) !inherits(tryCatch(msgpack_encode(x, max_depth = d), error = identity), "error"), NA); dmin <- which(ok)[1]
  b <- msgpack_encode(x, max_depth = dmin); dec_ok <- vapply(1:8, function(d) !inherits(tryCatch(msgpack_decode(b, max_depth = d), error = identity), "error"), NA)
  cat(sprintf("%-20s min encode depth %d ; min decode depth %d %s\n", case[[1]], dmin, which(dec_ok)[1], if (dmin == which(dec_ok)[1]) "" else "<-- DIFFER")) }
cat("== floats = shortest ==\n")
for (v in list(0.5, 0.1, 16777216.5, 1e39, -1e-46, 3.4028234663852886e38, 1.401298464324817e-45, NaN, Inf, -Inf, -0, NA_real_, 1.5)) { b <- msgpack_encode(v, floats = "shortest"); cat(sprintf("%-24s -> %-20s py: %-24s rt identical: %s\n", format(v, digits = 17), hex(b), py(b), identical(msgpack_decode(b), if (is.na(v) && !is.nan(v)) NULL else v))) }
cat("== encode_seq ==\n")
show("seq of NULL elements", msgpack_encode_seq(list(NULL, NULL))); show("seq empty", msgpack_encode_seq(list())); show("seq named list", msgpack_encode_seq(list(a = 1, b = 2))); show("seq of atomic vector (not list)", msgpack_encode_seq(1:3)); show("seq data.frame", msgpack_encode_seq(data.frame(a = 1))); show("seq I(list)", msgpack_encode_seq(I(list(1, 2)))); show("seq NULL", msgpack_encode_seq(NULL))
show("seq pairlist", msgpack_encode_seq(pairlist(1, 2)))
cat("== key order = bytewise order of encoded keys ==\n")
set.seed(3); bad <- 0
for (i in 1:300) { n <- sample(2:12, 1); nm <- unique(vapply(seq_len(n), function(j) paste(sample(c("a", "b", "z", "\u00e9", "\U0001F600", "A", "0", " "), sample(c(1:3, 31, 32, 33, 255, 256, 257), 1, prob = c(5, 5, 5, 1, 1, 1, .3, .3, .3)), TRUE), collapse = ""), ""))
  x <- setNames(as.list(seq_along(nm)), nm); b <- msgpack_encode(x); keys <- lapply(nm, msgpack_encode); cmpraw <- function(a, b) { n <- min(length(a), length(b)); d <- as.integer(a[seq_len(n)]) - as.integer(b[seq_len(n)]); d <- d[d != 0]; if (length(d)) sign(d[1]) else sign(length(a) - length(b)) }
  ord <- order(vapply(keys, function(k) paste(sprintf("%02x", as.integer(k)), collapse = ""), "")); expect <- c(msgpack_encode(msgpack_map())[0], unlist(lapply(ord, function(j) c(keys[[j]], msgpack_encode(j)))))
  head <- if (length(nm) <= 15) as.raw(0x80 + length(nm)) else NULL; if (!identical(b, c(head, expect))) bad <- bad + 1
  if (!identical(msgpack_encode(x[sample(length(x))]), b)) bad <- bad + 1 }
cat("order mismatches:", bad, "of 300\n")
m <- msgpack_map(list(1L, -1L, 200L, "a", "", TRUE, FALSE, NULL, 1.5, as.raw(1), list(), 70000L, -40L, msgpack_ext(1, raw(1)), .POSIXct(1, "UTC"), strrep("k", 40)), as.list(1:16)); b <- msgpack_encode(m); d <- msgpack_decode(b)
ks <- vapply(d$keys, function(k) hex(msgpack_encode(k)), ""); cat("mixed keys sorted bytewise:", !is.unsorted(ks), " permutation-stable:", identical(b, msgpack_encode(msgpack_map(rev(unclass(m)$keys), rev(unclass(m)$values)))), "\n")
