# msgpack_read() and msgpack_read_seq() without each, on loopback sockets.
source("common.R")
py <- "./venv/bin/python"
sig <- function(r) if (inherits(r, "caught")) sprintf("<%s%s> %s", r$class, if (!is.null(r$status)) paste0(" ", r$status, " @", format(r$offset)) else "", r$msg) else paste(deparse(r, width.cutoff = 200), collapse = "")
run <- function(port, blocking, delay, pieces, f) {
  system2(py, c("srv_pieces.py", port, delay, pieces), wait = FALSE, stdout = FALSE)
  Sys.sleep(0.7)
  con <- socketConnection("127.0.0.1", port, open = "rb", blocking = blocking, timeout = 30)
  on.exit(close(con))
  t0 <- Sys.time(); r <- try1(f(con))
  cat(sprintf("   after %.2f s: %s\n", as.numeric(Sys.time() - t0, units = "secs"), substr(sig(r), 1, 200)))
}
cat("== non-blocking, msgpack_read_seq(con): 3 objects sent 1 s apart (server holds the socket open)\n"); run(47331, FALSE, 1, c("01", "02", "03"), function(con) msgpack_read_seq(con))
cat("== blocking, the same\n"); run(47332, TRUE, 1, c("01", "02", "03"), function(con) msgpack_read_seq(con))
cat("== non-blocking, msgpack_read(con): one array sent in two halves 1 s apart\n"); run(47333, FALSE, 1, c("9301", "0203"), function(con) msgpack_read(con))
cat("== blocking, the same\n"); run(47334, TRUE, 1, c("9301", "0203"), function(con) msgpack_read(con))
cat("== non-blocking, msgpack_read(con): nothing sent for 1 s, then the object\n"); run(47335, FALSE, 1, c("-", "93010203"), function(con) msgpack_read(con))
cat("== non-blocking, msgpack_read_seq(con, each): nothing sent for 1 s, then two objects\n"); run(47336, FALSE, 1, c("-", "0102"), function(con) msgpack_read_seq(con, each = identity))
cat("== non-blocking, msgpack_read_seq(con): nothing sent for 1 s, then two objects\n"); run(47337, FALSE, 1, c("-", "0102"), function(con) msgpack_read_seq(con))
