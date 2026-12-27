# Blocking socket: when does each() see an object? Server: 65,536 one-byte objects at t = 0, one more at t = 2, close at t = 4.
source("common.R")
port <- 47341
system2("./venv/bin/python", c("srv_pieces.py", port, 2, paste(rep("01", 65536), collapse = ""), "02"), wait = FALSE, stdout = FALSE)
Sys.sleep(0.7)
con <- socketConnection("127.0.0.1", port, open = "rb", blocking = TRUE, timeout = 30)
t0 <- Sys.time(); first <- NA; last <- NA; n <- 0
r <- msgpack_read_seq(con, each = function(v) { n <<- n + 1; if (n == 1) first <<- as.numeric(Sys.time() - t0, units = "secs"); if (v == 2L) last <<- as.numeric(Sys.time() - t0, units = "secs") })
close(con)
cat(sprintf("objects: %d; first object (sent at t = 0) reached each at %.2f s; the object sent at t = 2 reached each at %.2f s (the server closed at t = 4)\n", r, first, last))
