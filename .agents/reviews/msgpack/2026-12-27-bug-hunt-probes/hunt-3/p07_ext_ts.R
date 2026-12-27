source("common.R")
dec <- function(b, ...) tryCatch({ v <- msgpack_decode(b, ...); paste("decoded:", paste(capture.output(str(v)), collapse = " ")) }, error = function(e) paste0("ERR[", class(e)[1], "] ", conditionMessage(e)))
for (payload in list(as.raw(0x92), raw(0), raw(3), raw(5), raw(12), raw(16),
                     as.raw(c(0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0)),            # timestamp 64 with nanos = 2^30-1 >= 1e9
                     as.raw(c(0x3b, 0x9a, 0xca, 0x00, rep(0, 8))),              # timestamp 96 nanos = 1e9
                     as.raw(c(0, 0, 0, 0, 0, 0, 0, 5)),                         # timestamp 64 that fits timestamp 32 (not smallest)
                     as.raw(c(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 5)))) {          # timestamp 96 that fits timestamp 32
  b <- tryCatch(msgpack_encode(msgpack_ext(-1, payload)), error = function(e) e)
  if (inherits(b, "error")) { cat(sprintf("ext(-1, %2d bytes) encode ERR %s\n", length(payload), conditionMessage(b))); next }
  cat(sprintf("ext(-1, %2d bytes) -> %-34s valid=%s  %s\n   keep: %s\n", length(payload), hex(b), tryCatch(format(msgpack_validate(b)), error = function(e) conditionMessage(e)), dec(b), dec(b, ext = "keep")))
}
