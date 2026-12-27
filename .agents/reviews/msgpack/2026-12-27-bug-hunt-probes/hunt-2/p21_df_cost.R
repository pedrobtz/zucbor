# data_frame = TRUE: time against nesting depth x size, at the default max_depth.
source("common.R")
for (n in c(990000, 8e6)) {
  leaf <- c(as.raw(0xdd), be(n, 4), as.raw(rep(1L, n)))
  x <- c(rep(hx("91 81 a1 61"), 127), leaf)       # depth 255, within the default max_depth = 256
  mi <- if (n < 1e6) 1e6 else Inf
  t_off <- system.time(r0 <- msgpack_decode(x, max_items = mi))[["elapsed"]]
  t_on <- system.time(r1 <- msgpack_decode(x, max_items = mi, data_frame = TRUE))[["elapsed"]]
  cat(sprintf("127 levels of [{a: ...}] around %d ints (%.1f MiB), max_items = %s: data_frame = FALSE %.2f s, TRUE %.2f s\n", n, length(x) / 2^20, format(mi), t_off, t_on))
}
