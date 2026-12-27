test_that("an interrupt during a decode unwinds, and the input then decodes", {
  skip_heavy()
  # setTimeLimit() fires from the same R_CheckUserInterrupt() call sites as
  # Ctrl-C, which run every 65,536 items in both phases. Everything they
  # hold is R_alloc()ed or PROTECTed, so the unwind must leave nothing
  # behind (zucbor Stage 3; zuxml #37 for the technique).
  n <- 1.5e6
  x <- c(hex_raw("dd"), as.raw(c(n %/% 16777216, (n %/% 65536) %% 256, (n %/% 256) %% 256, n %% 256)),
         rep(as.raw(0x80), n))
  interrupted <- tryCatch({
    setTimeLimit(elapsed = 0.01, transient = TRUE)
    msgpack_decode(x, max_items = Inf, max_size = Inf)
    FALSE
  }, error = function(e) TRUE, finally = setTimeLimit())
  expect_true(interrupted)
  v <- msgpack_decode(x, max_items = Inf, max_size = Inf)
  expect_length(v, n)
})

test_that("the data frame shape scan checks for interrupts (#68)", {
  skip_heavy()
  # 127 levels of [{"a": ...}] around 500,000 fixints: each level's shape
  # scan skips everything inside it before anything is built, so the scans
  # are almost all the time, and the build ticks only at the end.
  n <- 5e5
  x <- c(rep(hex_raw("91 81 a1 61"), 127), hex_raw("dd"),
         as.raw(c(n %/% 2^24, (n %/% 2^16) %% 256, (n %/% 2^8) %% 256, n %% 256)),
         rep(as.raw(0x01), n))
  full <- system.time(msgpack_decode(x, data_frame = TRUE, max_items = Inf))[["elapsed"]]
  started <- proc.time()[["elapsed"]]
  msg <- tryCatch({
    setTimeLimit(elapsed = full / 20, transient = TRUE)
    msgpack_decode(x, data_frame = TRUE, max_items = Inf)
    "finished"
  }, error = conditionMessage, finally = setTimeLimit())
  took <- proc.time()[["elapsed"]] - started
  expect_match(msg, "reached elapsed time limit", fixed = TRUE)
  # Stopped inside the scans, not at the build's first check at the end.
  expect_lt(took, full / 2)
  expect_s3_class(msgpack_decode(x[-(1:4)], data_frame = TRUE, max_items = Inf), "data.frame")
})
