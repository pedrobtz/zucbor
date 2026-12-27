source("common.R")
n <- 3e6; set.seed(1)
x <- setNames(as.list(seq_len(n)), sprintf("k%08d", sample.int(n)))
t0 <- proc.time()[[3]]
r <- tryCatch({ setTimeLimit(elapsed = 0.2, transient = TRUE); b <- msgpack_encode(x); "returned normally" }, error = function(e) paste("error:", conditionMessage(e)))
setTimeLimit()
cat(sprintf("encode (3e6 shuffled names) under setTimeLimit(elapsed = 0.2): %s after %.2fs\n", r, proc.time()[[3]] - t0))
b <- msgpack_encode(x)
t0 <- proc.time()[[3]]
r <- tryCatch({ setTimeLimit(elapsed = 0.2, transient = TRUE); v <- msgpack_decode(b, max_items = Inf); "returned normally" }, error = function(e) paste("error:", conditionMessage(e)))
setTimeLimit()
cat(sprintf("decode of the same bytes under setTimeLimit(elapsed = 0.2):   %s after %.2fs\n", r, proc.time()[[3]] - t0))
# with a method in the input, R code runs, so the limit is seen at the next callback
registerS3method("as_msgpack", "tick", function(x, ...) 1L, envir = asNamespace("zumsgpack"))
y <- rep(list(structure(list(), class = "tick")), 2e6)
t0 <- proc.time()[[3]]
r <- tryCatch({ setTimeLimit(elapsed = 0.2, transient = TRUE); b2 <- msgpack_encode(y); "returned normally" }, error = function(e) paste("error:", conditionMessage(e)))
setTimeLimit()
cat(sprintf("encode of 2e6 objects with a method under the limit:          %s after %.2fs\n", r, proc.time()[[3]] - t0))
cat("next call after the interrupted one:", hex(msgpack_encode(list(a = 1L, b = "x"))), "\n")
