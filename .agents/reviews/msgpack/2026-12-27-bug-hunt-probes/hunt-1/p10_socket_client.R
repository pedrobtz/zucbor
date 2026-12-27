source("<W>/hunt-1/common.R")
args <- commandArgs(TRUE); port <- as.integer(args[1]); mode <- args[2]
Sys.sleep(1)  # let the server listen
t0 <- Sys.time(); el <- function() sprintf("%4.1fs", as.numeric(Sys.time() - t0, units = "secs"))
con <- switch(mode,
  nonblocking = socketConnection("127.0.0.1", port, open = "rb"),                       # R's default: blocking = FALSE
  blocking = socketConnection("127.0.0.1", port, open = "rb", blocking = TRUE),
  blocking_timeout = socketConnection("127.0.0.1", port, open = "rb", blocking = TRUE, timeout = 2),
  seq_nonblocking = socketConnection("127.0.0.1", port, open = "rb"),
  read_nonblocking = socketConnection("127.0.0.1", port, open = "rb"))
Sys.sleep(0.5)  # the first object has been sent by now
r <- tryCatch(withCallingHandlers(
  if (mode == "seq_nonblocking") msgpack_read_seq(con)
  else if (mode == "read_nonblocking") msgpack_read(con)
  else msgpack_read_seq(con, each = function(v) cat("  ", el(), "each got:", paste(capture.output(dput(v)), collapse = ""), "\n")),
  warning = function(w) { cat("  [warning]", conditionMessage(w), "\n"); invokeRestart("muffleWarning") }),
  error = function(e) { cat("  ERROR <", class(e)[1], "> ", conditionMessage(e), "\n", sep = ""); NULL })
cat("  ", el(), "returned:", paste(capture.output(dput(r)), collapse = ""), "\n")
close(con)
