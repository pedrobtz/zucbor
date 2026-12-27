source("common.R")
py <- "./venv/bin/python"
run <- function(port, blocking, delay, pieces, ...) {
  system2(py, c("srv_pieces.py", port, delay, pieces), wait = FALSE, stdout = FALSE)
  Sys.sleep(0.7)
  con <- socketConnection("127.0.0.1", port, open = "rb", blocking = blocking, timeout = 30)
  on.exit(close(con))
  t0 <- Sys.time()
  times <- numeric(); vals <- list()
  r <- try1(msgpack_read_seq(con, each = function(v) { times <<- c(times, as.numeric(Sys.time() - t0, units = "secs")); vals[[length(vals) + 1]] <<- v }, ...))
  list(result = r, each_at = round(times, 2), n = length(vals), total = round(as.numeric(Sys.time() - t0, units = "secs"), 2))
}
cat("== blocking socket: object 1 at t=0, object 2 at t=2, close at t=4\n")
str(run(47311, TRUE, 2, c("93010203", "a161")))
cat("== non-blocking socket: same\n")
str(run(47312, FALSE, 2, c("93010203", "a161")))
cat("== non-blocking socket: one object split in two pieces 2 s apart\n")
r <- run(47313, FALSE, 2, c("9301", "0203"))
str(r); if (inherits(r$result, "caught")) print(r$result)
