# Every limit straddled at limit - 1, limit and limit + 1 on every path that
# reaches it (.agents/assurance.md, Limits; #88, #90-#93).

test_that("max_depth is straddled on every path, for arrays, maps and tags (#88)", {
  nest <- list(
    array = function(n) nested(n),
    map = function(n) c(rep(as.raw(c(0xa1, 0x00)), n), as.raw(0x00)),
    tag = function(n) nested(n, 0xc6)
  )
  paths <- limit_paths()
  for (shape in names(nest)) {
    for (d in 2:4) {
      want <- if (d > 3) "zucbor_depth_limit" else "ok"
      got <- path_outcomes(paths, nest[[shape]](d), max_depth = 3)
      expect_identical(unname(got), rep(want, length(paths)),
                       info = paste(shape, d, names(got), collapse = " "))
    }
  }
})

test_that("the depth cap holds on every path under deterministic = TRUE (#88)", {
  skip_heavy()
  cap <- zucbor_info()$max_depth_cap
  nest <- list(
    array = function(n) nested(n),
    map = function(n) c(rep(as.raw(c(0xa1, 0x00)), n), as.raw(0x00)),
    tag = function(n) nested(n, 0xc6)
  )
  paths <- limit_paths()
  for (shape in names(nest)) {
    for (d in cap + -1:1) {
      want <- if (d > cap) "zucbor_depth_limit" else "ok"
      got <- path_outcomes(paths, nest[[shape]](d), max_depth = cap, deterministic = TRUE)
      expect_identical(unname(got), rep(want, length(paths)), info = paste(shape, d))
    }
  }
})

test_that("max_items is straddled on every path, tags and chunks counted (#90)", {
  # [1(0), (_ h'00', h'01')]: array, tag, 0, bytes and two chunks.
  x <- hex_raw("82 c1 00 5f 41 00 41 01 ff")
  paths <- limit_paths()
  for (m in 5:7) {
    want <- if (m < 6) "zucbor_item_limit" else "ok"
    got <- path_outcomes(paths, x, max_items = m)
    expect_identical(unname(got), rep(want, length(paths)), info = paste(m, names(got)))
  }
  # What follows a prefix is not read, so not counted.
  expect_identical(cbor_decode_prefix(c(x, hex_raw("83 01 02 03")), max_items = 6)$consumed, 9)
})

test_that("max_items is summed over a sequence, but counted per item with each = (#90)", {
  x <- hex_raw("82 01 02 82 01 02")          # two items of three
  paths <- limit_paths(sequence = TRUE)
  for (m in 5:7) {
    want <- if (m < 6) "zucbor_item_limit" else "ok"
    got <- path_outcomes(paths, x, max_items = m)
    expect_identical(unname(got), rep(want, length(paths)), info = paste(m, names(got)))
  }
  each <- limit_paths()$read_seq_each
  expect_identical(unname(path_outcomes(list(each), x, max_items = 2)), "zucbor_item_limit")
  expect_identical(each(x, max_items = 3), 2)
})

test_that("max_size is straddled on every path (#91)", {
  x <- hex_raw("83 01 02 03")
  paths <- limit_paths()
  for (s in 3:5) {
    want <- if (s < 4) "zucbor_size_limit" else "ok"
    got <- path_outcomes(paths, x, max_size = s)
    expect_identical(unname(got), rep(want, length(paths)), info = paste(s, names(got)))
  }
  seq_paths <- limit_paths(sequence = TRUE)
  for (s in 7:9) {
    want <- if (s < 8) "zucbor_size_limit" else "ok"
    got <- path_outcomes(seq_paths, c(x, x), max_size = s)
    expect_identical(unname(got), rep(want, length(seq_paths)), info = paste(s, names(got)))
  }
})

test_that("cbor_read() reads at most max_size + 1 bytes across the 64 KiB chunk (#91)", {
  # A byte string of exactly n bytes, head included.
  item <- function(n) c(hex_raw("5a"), writeBin(as.integer(n - 5), raw(), size = 4, endian = "big"),
                        as.raw(rep(1, n - 5)))
  path <- withr::local_tempfile(fileext = ".cbor")
  for (n in 65535:65537) {
    writeBin(item(n), path)
    for (s in 65535:65537) {
      info <- paste(n, s)
      for (f in list(cbor_read, cbor_read_seq)) {
        con <- file(path, "rb")
        got <- tryCatch({f(con, max_size = s); "ok"}, error = function(e) class(e)[1])
        consumed <- seek(con)
        close(con)
        expect_identical(got, if (n > s) "zucbor_size_limit" else "ok", info = info)
        # Never more than one byte past the limit.
        expect_identical(consumed, min(n, s + 1), info = info)
      }
    }
  }
})

test_that("each = holds one item of max_size bytes across the read block (#91)", {
  big <- c(hex_raw("5a"), writeBin(69995L, raw(), size = 4, endian = "big"), as.raw(rep(2, 69995)))
  x <- c(hex_raw("01"), big)                 # one byte, then 70,000
  path <- withr::local_tempfile(fileext = ".cbor")
  writeBin(x, path)
  for (s in 69999:70001) {
    con <- file(path, "rb")
    n <- 0
    got <- tryCatch({cbor_read_seq(con, each = function(item) n <<- n + 1, max_size = s); "ok"},
                    error = function(e) e)
    consumed <- seek(con)
    close(con)
    if (s < 70000) {
      expect_s3_class(got, "zucbor_size_limit")
      expect_identical(got$offset, 1)        # where the item that does not fit starts
      expect_identical(n, 1)                 # the item before it was delivered
      expect_identical(consumed, 1 + s)      # the short item, then a full buffer
    } else {
      expect_identical(got, "ok", info = paste(s))
      expect_identical(n, 2, info = paste(s))
      expect_identical(consumed, as.numeric(length(x)), info = paste(s))
    }
  }
})

test_that("max_cells is straddled on every path that builds (#92)", {
  frame <- cbor_encode(list(list(a = 1L, b = 2L, c = 3L), list(a = 4L, b = 5L, c = 6L)))
  paths <- build_paths()
  for (m in 5:7) {
    want <- if (m < 6) "zucbor_cell_limit" else "ok"
    got <- path_outcomes(paths, frame, data_frame = TRUE, max_cells = m)
    expect_identical(unname(got), rep(want, length(paths)), info = paste(m, names(got)))
  }
  # Each item of a sequence is its own frame: the limit is neither summed
  # nor applied to the first item only (#108).
  small <- cbor_encode(list(list(a = 1L), list(a = 2L)))      # 2 x 1
  seq_paths <- build_paths()[c("decode_seq", "read_seq", "read_seq_each")]
  for (m in 5:7) {
    want <- if (m < 6) "zucbor_cell_limit" else "ok"
    got <- path_outcomes(seq_paths, c(small, frame), data_frame = TRUE, max_cells = m)
    expect_identical(unname(got), rep(want, 3), info = paste(m, names(got)))
    got <- path_outcomes(seq_paths, c(frame, frame), data_frame = TRUE, max_cells = m)
    expect_identical(unname(got), rep(want, 3), info = paste(m, names(got)))
  }
})

test_that("every limit argument is checked at every entry point (#93)", {
  x <- hex_raw("00")
  paths <- limit_paths()
  bad <- list(0, -1, 0.5, NA, NA_real_, "1", c(1, 2), NULL, TRUE, 2^53 + 2)
  # The class of what each call raised and the argument it named, or "ok".
  outcome <- function(f, arg, v) {
    a <- list(x)
    a[arg] <- list(v)
    tryCatch({do.call(f, a); "ok"}, error = function(e) paste(class(e)[1], e$arg))
  }
  got <- want <- good <- character()
  for (name in names(paths)) {
    args <- c("max_depth", "max_size", "max_items",
              if (name %in% names(build_paths())) "max_cells")
    for (arg in args) {
      for (v in c(bad, if (arg == "max_depth") list(Inf, 1024))) {
        key <- paste(name, arg, deparse(v))
        got[key] <- outcome(paths[[name]], arg, v)
        want[key] <- paste("zucbor_invalid_argument", arg)
      }
      for (v in if (arg == "max_depth") list(1, 1023L) else list(1, 2^53, Inf)) {
        good[paste(name, arg, v)] <- outcome(paths[[name]], arg, v)
      }
    }
  }
  expect_identical(got, want)
  expect_identical(unname(good), rep("ok", length(good)), info = paste(names(good)[good != "ok"], collapse = "; "))
})
