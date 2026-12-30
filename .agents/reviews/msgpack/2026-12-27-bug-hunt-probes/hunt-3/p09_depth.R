source("common.R")
st <- function(expr) tryCatch({ expr; "ok" }, error = function(e) sub("^zumsgpack_", "", class(e)[1]))
nest <- function(leaf, n, wrap) { x <- leaf; for (i in seq_len(n)) x <- wrap(x); x }
wraps <- list(
  list   = function(x) list(x),
  named  = function(x) list(k = x),
  map    = function(x) msgpack_map(list(1L), list(x)),
  mapkey = function(x) msgpack_map(list(x), list(1L)),
  df     = function(x) { d <- data.frame(i = 1L); d$c <- list(x); d })      # 2 levels per wrap
leaves <- list(scalar = 1L, vec = 1:2, named_vec = c(a = 1L), ext = msgpack_ext(5, raw(1)), posixct = structure(5, class = c("POSIXct", "POSIXt")),
               date = structure(5, class = "Date"), ct_vec = structure(c(5, 6), class = c("POSIXct", "POSIXt")), empty = list(), null = NULL, raw = raw(3),
               df0 = data.frame(), df1 = data.frame(a = 1L), factor = factor("a"), bigint = msgpack_bigint("5"), ct_named = structure(c(a = 5), class = c("POSIXct", "POSIXt")))
leaf_levels <- c(scalar = 0, vec = 1, named_vec = 1, ext = 1, posixct = 1, date = 1, ct_vec = 2, empty = 1, null = 0, raw = 0, df0 = 1, df1 = 2, factor = 0, bigint = 0, ct_named = 2)
bad <- 0; n <- 0
for (wn in names(wraps)) for (ln in names(leaves)) for (k in c(0, 1, 2, 5)) {
  per <- if (wn == "df") 2 else 1
  true_depth <- per * k + leaf_levels[[ln]]
  x <- nest(leaves[[ln]], k, wraps[[wn]])
  for (d in unique(pmax(1, c(true_depth - 1, true_depth, true_depth + 1)))) {
    n <- n + 1
    enc <- st(b <- msgpack_encode(x, max_depth = d))
    want <- if (true_depth <= d) "ok" else "depth_limit"
    dec <- if (enc == "ok") st(msgpack_decode(b, max_depth = d)) else NA
    dec_tight <- if (enc == "ok" && true_depth >= 2) st(msgpack_decode(b, max_depth = true_depth - 1)) else NA   # the decoder's own count
    if (enc != want || (!is.na(dec) && dec != "ok") || (!is.na(dec_tight) && dec_tight != "depth_limit")) {
      bad <- bad + 1
      cat(sprintf("DEPTH %-7s x%d leaf=%-9s model depth=%d max_depth=%d: encode=%s (want %s) decode=%s decode(max_depth=depth-1)=%s\n", wn, k, ln, true_depth, d, enc, want, dec, dec_tight))
    }
  }
}
cat(n, "depth cases,", bad, "disagree\n")
# the cap: 1022, 1023, 1024 levels, each kind
for (wn in c("list", "named", "map", "mapkey")) for (k in c(1022, 1023, 1024)) {
  x <- nest(1L, k, wraps[[wn]])
  r <- st(b <- msgpack_encode(x, max_depth = 1023))
  r2 <- if (r == "ok") st(msgpack_decode(b, max_depth = 1023)) else NA
  cat(sprintf("cap %-6s levels=%d max_depth=1023: encode=%s decode=%s bytes=%s\n", wn, k, r, r2, if (r == "ok") length(b) else NA))
}
x <- nest(msgpack_ext(1, raw(1)), 1022, wraps$list); cat("1022 lists + ext at 1023:", st(msgpack_encode(x, max_depth = 1023)), "\n")
x <- nest(msgpack_ext(1, raw(1)), 1023, wraps$list); cat("1023 lists + ext at 1023:", st(msgpack_encode(x, max_depth = 1023)), "\n")
x <- nest(structure(1, class = "Date"), 1023, wraps$list); cat("1023 lists + Date at 1023:", st(msgpack_encode(x, max_depth = 1023)), "\n")
x <- nest(1L, 1023, wraps$list); cat("1023 lists default max_depth (256):", st(msgpack_encode(x)), "\n")
x <- nest(1L, 256, wraps$list); cat("256 lists default:", st(msgpack_encode(x)), " 257:", st(msgpack_encode(list(x))), "\n")
# max_depth argument values
for (md in list(0, -1, NA, NA_integer_, NaN, Inf, -Inf, 1.5, 1023, 1024, 1023L, 1024L, .Machine$integer.max, .Machine$integer.max + 1, 2^31, 2^53, 1e308, "5", TRUE, c(1, 2), integer(), NULL, 1 + 1e-12, 0.9999999, 1023.0000000001, list(5), factor(5), as.Date("2026-01-01"), 5i, bitwAnd(5L, 7L), structure(5, class = "foo"), 256 + 0i))
  cat(sprintf("max_depth=%-28s -> %s\n", paste(deparse(md), collapse = ""), try_enc(msgpack_encode(list(list(1)), max_depth = md))))
for (au in list(NA, 1, 0, "TRUE", c(TRUE, FALSE), NULL, logical(), structure(TRUE, class = "foo"), c(a = TRUE)))
  cat(sprintf("auto_unbox=%-22s -> %s\n", paste(deparse(au), collapse = ""), try_enc(msgpack_encode(1, auto_unbox = au))))
for (fl in list("double", "shortest", "short", "s", "d", "", NA, NA_character_, 1, c("shortest", "double"), c("double", "shortest"), character(), NULL, "Shortest", factor("shortest"), TRUE))
  cat(sprintf("floats=%-28s -> %s\n", paste(deparse(fl), collapse = ""), try_enc(msgpack_encode(0.5, floats = fl))))
