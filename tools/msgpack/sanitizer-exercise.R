# Drives the package's C code over the seed inputs and through every path
# the stages have built so far, with base R only: the sanitizer containers
# carry no testthat (native-checks.yaml). Grows with each stage.
#
#   Rscript tools/msgpack/sanitizer-exercise.R
library(zucbor)
source(file.path("tools", "msgpack", "fuzz-seeds.R"))

seeds <- c(zmp_suite_seeds(file.path("tests", "testthat", "fixtures", "msgpack",
                                     "msgpack-test-suite.tsv")),
           zmp_python_seeds(file.path("tests", "testthat", "fixtures", "msgpack",
                                      "python-msgpack.tsv")),
           zmp_hostile())
n <- 0L
for (x in seeds) {
  for (seq in c(FALSE, TRUE)) for (dup in c(FALSE, TRUE)) {
    msgpack_validate(x, sequence = seq, duplicate_keys = dup)
    msgpack_validate(x, sequence = seq, duplicate_keys = dup, max_depth = 3L,
                     max_items = 5)
    n <- n + 2L
  }
}

# Stage 2: every seed decoded under every option set, faults included.
decoded <- 0L
options <- expand.grid(simplify = c("preserve", "none"),
                       map_keys = c("auto", "map", "string"),
                       big_integers = c("bigint", "double", "error"),
                       duplicate_keys = c(FALSE, TRUE), stringsAsFactors = FALSE)
for (x in seeds) {
  for (i in seq_len(nrow(options))) {
    o <- options[i, ]
    for (f in list(msgpack_decode, msgpack_decode_seq)) {
      r <- tryCatch(f(x, simplify = o$simplify, map_keys = o$map_keys,
                      big_integers = o$big_integers, duplicate_keys = o$duplicate_keys),
                    zumsgpack_error = function(e) NULL)
      decoded <- decoded + 1L
    }
  }
}

# Stage 3: every decoded seed encoded again under both float options and a
# tight depth, faults included; and encoder faults raised from deep inside
# maps, whose key buffers must be freed by their owners.
encoded <- 0L
for (x in seeds) {
  v <- tryCatch(msgpack_decode(x, duplicate_keys = TRUE), zumsgpack_error = function(e) NULL)
  for (fl in c("double", "shortest")) for (d in c(256L, 2L)) {
    tryCatch(msgpack_encode(v, floats = fl, max_depth = d), zumsgpack_error = function(e) NULL)
    encoded <- encoded + 1L
  }
}
bad <- msgpack_map(list(list(1L, 2L), "b", msgpack_ext(1, raw(3))), list(1L, list(x = 1i), 2L))
for (i in 1:200) tryCatch(msgpack_encode(bad), zumsgpack_error = function(e) NULL)

# Stage 4: handlers on every type the seeds hold, one of which errors, the
# timestamp conversion both ways, and as_msgpack() methods, one of which
# errors from inside a map key.
h <- lapply(-128:127, function(t) if (t == 5L) function(d) stop("no") else function(d) length(d))
names(h) <- as.character(-128:127)
for (x in seeds) {
  tryCatch(msgpack_decode(x, ext_handlers = h), zumsgpack_error = function(e) NULL)
  tryCatch(msgpack_decode(x, ext = "keep"), zumsgpack_error = function(e) NULL)
}
registerS3method("as_msgpack", "zmp_ex", function(x, ...) msgpack_ext(3, as.raw(unclass(x))))
registerS3method("as_msgpack", "zmp_ex_bad", function(x, ...) stop("no"))
times <- structure(c(0, -1.5, 2^34, 1e9 + 0.123456, NA), class = c("POSIXct", "POSIXt"))
for (i in 1:200) {
  msgpack_decode(msgpack_encode(list(times, as.Date("2024-02-29"), structure(1:3, class = "zmp_ex"))))
  tryCatch(msgpack_encode(msgpack_map(list(structure(1, class = "zmp_ex_bad")), list(1))),
           error = function(e) NULL)
}

# Stage 5: every seed as a prefix, and the seeds back to back as a stream
# in blocks of 1, 3 and 7 bytes, faults included.
for (x in seeds) tryCatch(msgpack_decode_prefix(c(x, as.raw(0xc1))), zumsgpack_error = function(e) NULL)
stream_opts <- zucbor:::zmp_read_options(.mode = 3L, .max_size = 64 * 1024^2, .call = NULL)
bytes <- unlist(seeds[seq(1, length(seeds), by = 3)])
for (chunk in c(1L, 3L, 7L)) {
  con <- rawConnection(bytes)
  tryCatch(zucbor:::zmp_read_stream(con, function(v) NULL, stream_opts, NULL, chunk),
           zumsgpack_error = function(e) NULL)
  close(con)
}
# A fault in the build, and a handler's error, after good objects in the
# same block: the build catches its own fault and returns what it built
# (#46, #51).
good <- as.raw(c(0x01, 0xa1, 0x61, 0x92, 0x01, 0x02, 0xd4, 0x05, 0x07))
faults <- list(
  list(as.raw(c(0x92, 0x01, 0xa2, 0x61, 0x00)), list()),
  list(as.raw(c(0x91, 0xcf, rep(0xff, 8))), list(big_integers = "error")),
  list(as.raw(c(0x82, 0x01, 0x01, 0xa1, 0x31, 0x02)), list(map_keys = "string")),
  list(as.raw(c(0x92, 0x81, 0xa1, 0x61, 0x01, 0x81, 0xa1, 0x62, 0x02)),
       list(data_frame = TRUE, max_cells = 3)),
  list(as.raw(c(0x91, 0xd4, 0x05, 0x00)),
       list(ext_handlers = list("5" = function(d) if (d[[1L]] == 0) stop("no") else d))),
  list(as.raw(0xc1), list())
)
for (f in faults) {
  for (chunk in c(1L, 7L, 65536L)) {
    con <- rawConnection(c(good, f[[1L]]))
    opts <- do.call(zucbor:::zmp_read_options, c(f[[2L]], list(.mode = 3L, .max_size = 64 * 1024^2,
                                                                  .call = NULL)))
    tryCatch(zucbor:::zmp_read_stream(con, function(v) NULL, opts, NULL, chunk),
             zumsgpack_error = function(e) NULL)
    close(con)
  }
}

# Stage 6: every seed as data frames and annotated, faults included, and a
# wide frame against the cell budget.
for (x in seeds) {
  tryCatch(msgpack_decode(x, data_frame = TRUE, max_cells = 50), zumsgpack_error = function(e) NULL)
  tryCatch(msgpack_annotate(x), zumsgpack_error = function(e) NULL)
  tryCatch(msgpack_annotate(x, sequence = TRUE), zumsgpack_error = function(e) NULL)
}
wide <- msgpack_encode(lapply(1:300, function(i) stats::setNames(list(i), paste0("k", i))))
invisible(tryCatch(msgpack_decode(wide, data_frame = TRUE, max_cells = 1000),
                   zumsgpack_error = function(e) NULL))
invisible(msgpack_decode(wide, data_frame = TRUE))
df <- data.frame(a = 1:3, b = c("x", NA, "z"), t = structure(c(0, 1.5, NA), class = c("POSIXct", "POSIXt")))
df$l <- list(1:2, NULL, list(a = 1))
for (i in 1:100) msgpack_decode(msgpack_encode(df), data_frame = TRUE)

# Stage 13 (encoder review): strings translated to UTF-8 in every session
# the machine has, holes and bytes refused; data frame columns converted or
# refused, classed list columns among them; malformed classed lists, ext -1
# payloads, non-character bigints and S4 objects refused;
# and a sequence long enough to reach the interrupt check.
fails <- function(expr) tryCatch({ expr; FALSE }, zumsgpack_error = function(e) TRUE)
latin <- c("caf\xe9", strrep("\x80\xe9\xff", 4000), "\x81", "a\x9db")
Encoding(latin) <- "latin1"
native <- c("plain", "caf\xc3\xa9", "caf\xe9", strrep("\xe9", 9000), "\xff")
ctype <- Sys.getlocale("LC_CTYPE")
for (l in c(ctype, "C", "en_US.ISO8859-1", "en_US.ISO-8859-1", "en_US.UTF-8")) {
  if (!nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", l)))) next
  for (s in c(as.list(latin), as.list(native))) fails(msgpack_encode(s))
  fails(msgpack_encode(stats::setNames(list(1), native[[3]])))
}
invisible(Sys.setlocale("LC_CTYPE", ctype))
registerS3method("as_msgpack", "zmp_ex_col", function(x, ...) as.character(unclass(x)))
cols <- data.frame(a = 1:3)
cols$p <- structure(4:6, class = "zmp_ex_col")
cols$f <- factor(c("x", NA, "y"), exclude = NULL)
for (i in 1:100) msgpack_decode(msgpack_encode(cols), data_frame = TRUE)
inner <- data.frame(a = 1:3)
inner$d <- data.frame(b = 1:3)
lt <- data.frame(a = 1:2)
lt$p <- as.POSIXlt(c(0, 1), origin = "1970-01-01", tz = "UTC")
refused <- c(fails(msgpack_encode(inner)), fails(msgpack_encode(lt)),
             fails(msgpack_encode(`Encoding<-`("caf\xe9", "bytes"))))
for (x in list(structure(list(-1L, as.raw(1:3)), names = c("type", "data"), class = "msgpack_ext"),
               structure(list(1L, raw(2)), names = c("data", "type"), class = "msgpack_ext"),
               structure(list(keys = list("a")), class = "msgpack_map"),
               structure(1:2, class = "msgpack_map"),
               structure(5L, levels = "a", class = "factor"),
               structure(1, class = "msgpack_bigint"), structure(1:3, class = "data.frame"),
               structure(list(r = structure(list(a = 1:2, b = 3:4), class = "zmp_ex_rcrd")),
                         row.names = 1:2, class = "data.frame"))) {
  refused <- c(refused, fails(msgpack_encode(x)))
}
methods::setClass("zmp_ex_s4", contains = "numeric", where = environment())
refused <- c(refused, fails(msgpack_encode(methods::new("zmp_ex_s4", 1))))
stopifnot(all(refused))
invisible(msgpack_encode(data.frame(a = integer(0)), max_depth = 1L))
# The str preview's escapes and its cut, at every offset of a control.
for (k in 0:34) {
  invisible(msgpack_annotate(msgpack_encode(paste0(strrep("a", k), "\u202e\u0085\u0001\"\u00e9"))))
}
invisible(msgpack_encode(seq_len(200000)))
invisible(msgpack_encode(lapply(seq_len(70000), function(i) i %% 7L)))

# Stage 13 (tests review, #77): the paths the sections above leave out,
# each result checked, so that this is an oracle and not only a crash
# test. The readers by path and by connection through zmp_open_input():
# a file, gzip magic read as bytes, an empty file, a missing one, a
# directory, an unopened and an open connection, an endless one held to
# max_size; and msgpack_read_seq(each =) over every fault kind above, by
# path, with an error in each.
classed <- function(expr) tryCatch({ expr; "none" }, error = function(e) class(e)[1L])
dir <- tempfile("zmp-ex")
dir.create(dir)
path <- file.path(dir, "one.msgpack")
writeBin(as.raw(c(0x92, 0x01, 0xa1, 0x61)), path)
stopifnot(identical(msgpack_read(path), list(1L, "a")),
          identical(msgpack_read(file(path)), list(1L, "a")),
          identical(msgpack_read_seq(path), list(list(1L, "a"))))
gz <- file.path(dir, "gz.msgpack")
writeBin(as.raw(c(0x1f, 0x8b, 0x08)), gz)
gz_fault <- tryCatch(msgpack_read(gz), zumsgpack_error = identity)
stopifnot(identical(gz_fault$status, "ZMP_ERR_TRAILING"), identical(gz_fault$offset, 1))
empty <- file.path(dir, "empty.msgpack")
invisible(file.create(empty))
stopifnot(identical(classed(msgpack_read(empty)), "zumsgpack_parse_error"),
          identical(msgpack_read_seq(empty), list()),
          identical(msgpack_read_seq(empty, each = identity), 0),
          identical(classed(msgpack_read(file.path(dir, "missing"))), "zumsgpack_io_error"),
          identical(classed(msgpack_read_seq(file.path(dir, "missing"))), "zumsgpack_io_error"),
          identical(classed(msgpack_read(dir)), "zumsgpack_invalid_argument"))
for (i in 1:50) {
  con <- rawConnection(rep(as.raw(0x01), 1e5))
  stopifnot(identical(classed(msgpack_read(con, max_size = 1000)), "zumsgpack_size_limit"),
            seek(con) == 1001)
  close(con)
}
for (f in faults) {
  p <- file.path(dir, "fault.msgpack")
  writeBin(c(good, f[[1L]]), p)
  got <- list()
  e <- classed(do.call(msgpack_read_seq, c(list(p, each = function(v) got[[length(got) + 1L]] <<- v),
                                            f[[2L]])))
  stopifnot(startsWith(e, "zumsgpack_"), length(got) == 4L)
}
stopifnot(identical(classed(msgpack_read_seq(path, each = function(v) stop("no"))), "simpleError"),
          identical(classed(msgpack_read_seq(path, max_size = 3, each = identity)),
                    "zumsgpack_size_limit"))
unlink(dir, recursive = TRUE)

# Hand-built encoder objects: a msgpack_map and a msgpack_ext as their
# constructors and the decoder make them, and as lists of the same shape.
hand <- list(structure(list(keys = list(1L, "k"), values = list(TRUE, NULL)), class = "msgpack_map"),
             structure(list(type = 5L, data = as.raw(1:3)), class = "msgpack_ext"),
             msgpack_decode(as.raw(c(0x82, 0x01, 0xc3, 0xa1, 0x6b, 0xc0)), map_keys = "map"),
             msgpack_decode(as.raw(c(0xc7, 0x03, 0x05, 0x01, 0x02, 0x03)), ext = "keep"))
for (i in 1:100) {
  stopifnot(identical(msgpack_encode(hand[[1L]]), msgpack_encode(hand[[3L]])),
            identical(msgpack_encode(hand[[2L]]), msgpack_encode(hand[[4L]])))
}

# The interrupt unwinds: a time limit of a twentieth of the call's own time
# fires at the next C interrupt check, in the check, the build, a data
# frame's shape scan, the stream reader's build under R_tryCatchError(),
# with handlers' values held, and in each loop of the encoder. Each must
# stop with R's time-limit error and leave the package working.
Sys.setenv(LANGUAGE = "en")
stopped <- function(run) {
  full <- system.time(run())[["elapsed"]]
  msg <- tryCatch({
    setTimeLimit(elapsed = full / 20, transient = TRUE)
    run()
    "finished"
  }, error = conditionMessage, finally = setTimeLimit())
  grepl("elapsed time limit", msg, fixed = TRUE)
}
big <- 1.5e6
maps <- c(as.raw(c(0xdd, big %/% 2^24, (big %/% 2^16) %% 256, (big %/% 2^8) %% 256, big %% 256)),
          rep(as.raw(0x80), big))
handled <- c(maps[1:5], as.raw(c(0xd4, 0x05, 0x01)), maps[-(1:6)])
frames <- c(rep(as.raw(c(0x91, 0x81, 0xa1, 0x61)), 127), maps)
keys <- sprintf("k%07d", seq_len(3e5))
interrupts <- list(
  function() msgpack_decode(maps, max_items = Inf),
  function() msgpack_decode(handled, max_items = Inf, ext_handlers = list("5" = function(d) 1L)),
  function() msgpack_decode(frames, max_items = Inf, data_frame = TRUE),
  function() {
    con <- rawConnection(maps)
    on.exit(close(con))
    msgpack_read_seq(con, max_items = Inf, each = function(v) NULL)
  },
  function() msgpack_encode(stats::runif(3e6)),
  function() msgpack_encode(rep(list(1L), 3e6)),
  function() msgpack_encode(stats::setNames(rep(list(1L), length(keys)), rev(keys))))
for (run in interrupts) stopifnot(stopped(run))
stopifnot(length(msgpack_decode(maps, max_items = Inf)) == big)

cat(sprintf("==> %d checks, %d decodes and %d encodes over %d seeds; handlers, timestamps, streams, frames, annotations, readers, interrupts\n",
            n, decoded, encoded, length(seeds)))
