test_that("length headers claiming more than the input are truncation at offset 0", {
  # Hostile inputs of design section 15, each a permanent regression.
  for (h in c("dd ff ff ff ff", "df ff ff ff ff", "db ff ff ff ff 61 62",
              "c6 ff ff ff ff 00", "c9 ff ff ff ff 01 00", "dc ff ff", "de ff ff 01")) {
    e <- fault_of(hex_raw(h))
    expect_s3_class(e, "zumsgpack_parse_error")
    expect_identical(e$status, "ZMP_ERR_TRUNCATED", info = h)
    expect_identical(e$offset, 0, info = h)
  }
})

test_that("a map count is checked against two bytes per pair", {
  # One pair needs two bytes: 0x81 with one byte left is truncated before
  # anything is walked.
  e <- fault_of(hex_raw("81 01"))
  expect_identical(e$offset, 0)
  valid("81 01 02")
})

test_that("a million nested arrays fail at the depth limit, not the C stack", {
  x <- c(rep(as.raw(0x91), 1e6), as.raw(0xc0))
  e <- fault_of(x)
  expect_s3_class(e, "zumsgpack_depth_limit")
  expect_s3_class(e, "zumsgpack_limit_error")
  expect_identical(e$limit, "max_depth")
  expect_identical(e$limit_value, 256)
  expect_identical(e$offset, 256)
  expect_s3_class(fault_of(x, max_depth = 1023L), "zumsgpack_depth_limit")
})

test_that("max_depth counts arrays, maps and exts, and 1023 is the ceiling", {
  nest <- function(n, byte = 0x91) c(rep(as.raw(byte), n), as.raw(0xc0))
  expect_true(msgpack_validate(nest(1023), max_depth = 1023L))
  expect_s3_class(fault_of(nest(1024), max_depth = 1023L), "zumsgpack_depth_limit")
  expect_error(msgpack_validate(nest(1), max_depth = 1024L),
               class = "zumsgpack_invalid_argument")
  expect_true(msgpack_validate(nest(3), max_depth = 3L))
  expect_s3_class(fault_of(nest(4), max_depth = 3L), "zumsgpack_depth_limit")
  # Maps: {nil: {nil: nil}} is two levels.
  expect_true(msgpack_validate(hex_raw("81 c0 81 c0 c0"), max_depth = 2L))
  expect_s3_class(fault_of(hex_raw("81 c0 81 c0 c0"), max_depth = 1L),
                  "zumsgpack_depth_limit")
  # An ext is one level, as a tag is in zucbor.
  expect_true(msgpack_validate(hex_raw("d4 05 00"), max_depth = 1L))
  expect_true(msgpack_validate(hex_raw("91 d4 05 00"), max_depth = 2L))
  expect_s3_class(fault_of(hex_raw("91 d4 05 00"), max_depth = 1L),
                  "zumsgpack_depth_limit")
})

test_that("the 1023 ceiling is straddled on decode, encode, annotate and the stream (#40)", {
  # The ceiling is written twice, in C and in R; they must agree.
  cap <- zumsgpack_info()$max_depth_cap
  expect_identical(cap, 1023L)
  expect_identical(zmp_max_depth_cap(), cap)
  nests <- list(
    arrays = function(n) c(rep(as.raw(0x91), n), as.raw(0xc0)),
    maps = function(n) c(rep(hex_raw("81 a1 61"), n), as.raw(0xc0))
  )
  for (kind in names(nests)) {
    at <- nests[[kind]](cap)
    over <- nests[[kind]](cap + 1L)
    path <- withr::local_tempfile(fileext = ".msgpack")
    writeBin(at, path)
    for (df in c(FALSE, TRUE)) {
      v <- msgpack_decode(at, max_depth = cap, data_frame = df)
      expect_identical(msgpack_encode(v, max_depth = cap), at, info = kind)
      expect_error(msgpack_encode(list(v), max_depth = cap), class = "zumsgpack_depth_limit")
      e <- expect_error(msgpack_decode(over, max_depth = cap, data_frame = df),
                        class = "zumsgpack_depth_limit")
      expect_identical(e$limit_value, as.numeric(cap), info = kind)
    }
    # Here every byte is a line of its own: a head, or a str's one byte.
    expect_length(msgpack_annotate(at, max_depth = cap), length(at))
    expect_error(msgpack_annotate(over, max_depth = cap), class = "zumsgpack_depth_limit")
    got <- list()
    expect_identical(msgpack_read_seq(path, max_depth = cap,
                                      each = function(x) got[[1L]] <<- x), 1)
    expect_identical(got[[1L]], msgpack_decode(at, max_depth = cap), info = kind)
    writeBin(over, path)
    expect_error(msgpack_read_seq(path, max_depth = cap, each = identity),
                 class = "zumsgpack_depth_limit")
    # One over the ceiling is an argument error on every path.
    for (f in list(function() msgpack_decode(at, max_depth = cap + 1L),
                   function() msgpack_encode(1L, max_depth = cap + 1L),
                   function() msgpack_annotate(at, max_depth = cap + 1L),
                   function() msgpack_validate(at, max_depth = cap + 1L),
                   function() msgpack_read_seq(path, max_depth = cap + 1L, each = identity))) {
      expect_error(f(), class = "zumsgpack_invalid_argument")
    }
  }
})

test_that("max_items is straddled inside a scalar run and across its blocks (#41)", {
  # The run counts a block of up to 65,536 fixed-size scalars at a time,
  # never more than the budget plus one, so a fault names the element that
  # crossed the limit: in an array 32 of n fixints the k-th element is the
  # (k + 1)-th object, at offset 4 + k.
  n <- 70000
  x <- c(hex_raw("dd 00 01 11 70"), rep(as.raw(0x01), n))
  floats <- hex_raw("93", rep("cb 00 00 00 00 00 00 00 00", 3))
  path <- withr::local_tempfile(fileext = ".msgpack")
  where <- function(f) {
    r <- tryCatch(f(), zumsgpack_error = identity)
    if (inherits(r, "zumsgpack_item_limit")) r$offset
    else if (inherits(r, "error")) class(r)[1L] else "ok"
  }
  cases <- list(
    list(hex_raw("93 01 02 03"), 2, 2), list(hex_raw("93 01 02 03"), 3, 3),
    list(hex_raw("93 01 02 03"), 4, "ok"),
    list(x, n + 2, "ok"), list(x, n + 1, "ok"), list(x, n, 70004),
    list(x, 66000, 66004), list(x, 65537, 65541), list(x, 65536, 65540),
    list(x, 65535, 65539),
    list(floats, 2, 10), list(floats, 3, 19), list(floats, 4, "ok")
  )
  for (cs in cases) {
    bytes <- cs[[1L]]
    lim <- cs[[2L]]
    writeBin(bytes, path)
    info <- sprintf("%d bytes at max_items %s", length(bytes), format(lim, scientific = FALSE))
    expect_identical(where(function() msgpack_validate(bytes, max_items = lim, error = TRUE)),
                     cs[[3L]], info = info)
    expect_identical(where(function() msgpack_decode(bytes, max_items = lim)), cs[[3L]], info = info)
    expect_identical(where(function() msgpack_read_seq(path, max_items = lim, each = identity)),
                     cs[[3L]], info = info)
  }
  expect_identical(msgpack_decode(x, max_items = n + 1), rep(1L, n))
})

test_that("max_items counts every object", {
  x <- hex_raw("93 01 02 03")     # four objects
  expect_true(msgpack_validate(x, max_items = 4))
  e <- fault_of(x, max_items = 3)
  expect_s3_class(e, "zumsgpack_item_limit")
  expect_identical(e$limit, "max_items")
  expect_identical(e$limit_value, 3)
  expect_identical(e$offset, 3)
  # A map's keys and values are each an object: {1: 2} is three.
  expect_true(msgpack_validate(hex_raw("81 01 02"), max_items = 3))
  expect_s3_class(fault_of(hex_raw("81 01 02"), max_items = 2), "zumsgpack_item_limit")
  # In a sequence the count runs across the objects.
  expect_s3_class(fault_of(hex_raw("01 02 03"), sequence = TRUE, max_items = 2),
                  "zumsgpack_item_limit")
})

test_that("max_size is checked before the walk", {
  e <- fault_of(hex_raw("93 01 02 03"), max_size = 3)
  expect_s3_class(e, "zumsgpack_size_limit")
  expect_identical(e$limit, "max_size")
  expect_identical(e$limit_value, 3)
  expect_true(msgpack_validate(hex_raw("93 01 02 03"), max_size = 4))
})

test_that("#35: max_size is straddled on every path that reads an input", {
  # One object of max_size - 1, max_size and max_size + 1 bytes: a bin 8 of
  # n bytes is n + 2 on the wire. msgpack_read_seq(each =) holds each object
  # to the limit, the others the whole input; here they are the same.
  limit <- 20
  for (size in limit + -1:1) {
    x <- msgpack_encode(as.raw(seq_len(size - 2L)))
    expect_length(x, size)
    path <- withr::local_tempfile(fileext = ".msgpack")
    writeBin(x, path)
    paths <- list(
      decode = function(lim) msgpack_decode(x, max_size = lim),
      decode_seq = function(lim) msgpack_decode_seq(x, max_size = lim),
      decode_prefix = function(lim) msgpack_decode_prefix(x, max_size = lim),
      validate = function(lim) msgpack_validate(x, max_size = lim, error = TRUE),
      annotate = function(lim) msgpack_annotate(x, max_size = lim),
      read = function(lim) msgpack_read(path, max_size = lim),
      read_seq = function(lim) msgpack_read_seq(path, max_size = lim),
      read_seq_each = function(lim) msgpack_read_seq(path, max_size = lim, each = identity)
    )
    # Without the limit, each path gives its known answer (#86).
    payload <- as.raw(seq_len(size - 2L))
    expect_identical(paths$decode(Inf), payload)
    expect_identical(paths$decode_seq(Inf), list(payload))
    expect_identical(paths$decode_prefix(Inf), list(value = payload, consumed = size))
    expect_identical(paths$read(Inf), payload)
    expect_identical(paths$read_seq_each(Inf), 1)
    for (p in names(paths)) {
      info <- sprintf("%s, an input of %d bytes, max_size %d", p, size, limit)
      res <- tryCatch(paths[[p]](limit), error = identity)
      if (size <= limit) {
        # At and below the limit, the answer is the one without it (#86).
        expect_identical(res, paths[[p]](Inf), info = info)
      } else {
        expect_s3_class(res, "zumsgpack_size_limit")
        expect_identical(res$limit, "max_size", info = info)
        expect_identical(res$limit_value, limit, info = info)
      }
    }
    expect_identical(msgpack_validate(x, max_size = limit), size <= limit)
  }
})

test_that("limits must be positive whole numbers", {
  x <- hex_raw("c0")
  for (bad in list(0, -1, 1.5, NA, NaN, "1", c(1, 2), NULL)) {
    expect_error(msgpack_validate(x, max_items = bad), class = "zumsgpack_invalid_argument")
    expect_error(msgpack_validate(x, max_depth = bad), class = "zumsgpack_invalid_argument")
    expect_error(msgpack_validate(x, max_size = bad), class = "zumsgpack_invalid_argument")
  }
  expect_error(msgpack_validate(x, max_depth = Inf), class = "zumsgpack_invalid_argument")
  expect_true(msgpack_validate(x, max_items = Inf, max_size = Inf))
})

test_that("the reserved byte 0xc1 is a parse error wherever it appears", {
  for (h in c("c1", "91 c1", "81 c1 c0", "81 c0 c1")) {
    e <- fault_of(hex_raw(h))
    expect_identical(e$status, "ZMP_ERR_RESERVED", info = h)
    expect_s3_class(e, "zumsgpack_parse_error")
  }
})

test_that("a classed number is refused as every limit, on every entry point (#66)", {
  path <- withr::local_tempfile(fileext = ".msgpack")
  writeBin(hex_raw("01"), path)
  # 1e6 as an integer64: its bits read as a double are about 4.9e-318.
  classed <- list(fake_integer64(4.940656e-318), I(10), structure(10, class = "units"))
  for (arg in c("max_depth", "max_size", "max_items", "max_cells")) {
    routes <- entry_routes(arg, path, encode = arg == "max_depth")
    for (route in names(routes)) {
      for (v in classed) {
        e <- expect_error(routes[[route]](v), class = "zumsgpack_invalid_argument",
                          info = paste(route, arg, class(v)[1]))
        expect_identical(e$arg, arg, info = paste(route, arg))
      }
      # The same number unclassed is a limit.
      expect_no_error(routes[[route]](10))
    }
  }
})

test_that("every entry point's default limits are zumsgpack_info()'s (#74, #81)", {
  lim <- zmp_default_limits()
  expect_identical(zumsgpack_info()$limits, lim)
  fns <- list(msgpack_decode = msgpack_decode, msgpack_decode_seq = msgpack_decode_seq,
              msgpack_decode_prefix = msgpack_decode_prefix, msgpack_validate = msgpack_validate,
              msgpack_annotate = msgpack_annotate, msgpack_read = msgpack_read,
              msgpack_read_seq = msgpack_read_seq, msgpack_encode = msgpack_encode,
              msgpack_encode_seq = msgpack_encode_seq,
              # The readers pass `...` on through it, with these defaults.
              zmp_read_options = zmp_read_options)
  seen <- character()
  for (fn in names(fns)) {
    f <- formals(fns[[fn]])
    for (arg in intersect(names(f), names(lim))) {
      expect_identical(eval(f[[arg]], baseenv()), lim[[arg]], info = paste(fn, arg))
      seen <- c(seen, paste(fn, arg))
    }
  }
  # Every limit of every route is among them.
  expect_length(seen, 25L)
})
