source("common.R")
n <- 3e6; set.seed(1)
x <- setNames(as.list(seq_len(n)), sprintf("k%08d", sample.int(n)))
cat("READY\n"); flush(stdout())
t0 <- proc.time()[[3]]
r <- tryCatch({ b <- msgpack_encode(x); sprintf("returned normally, %d bytes", length(b)) }, interrupt = function(i) "interrupt condition")
cat(sprintf("child: %s %.2fs after the encode began\n", r, proc.time()[[3]] - t0))
