# A valid MessagePack sequence whose first bytes are a compression magic number.
source("common.R")
sig <- function(r) if (inherits(r, "caught")) sprintf("<%s%s> %s", r$class, if (!is.null(r$status)) paste0(" ", r$status, " @", format(r$offset)) else "", r$msg) else paste(deparse(r, width.cutoff = 200), collapse = "")
cases <- list(
  "gzip magic 1f 8b: 31, then a map of 11 pairs" = c(hx("1f 8b"), rep(hx("01 02"), 0), unlist(lapply(1:11, function(i) c(as.raw(i), as.raw(0xc3))))),
  "bzip2 magic 'BZh': 66, 90, 104, 1, 2"         = hx("42 5a 68 01 02"),
  "xz magic fd 37 7a 58 5a 00: -3, 55, 122, 88, 90, 0, 7" = hx("fd 37 7a 58 5a 00 07"),
  "bzip2 magic 'BZh91AY&SY': ten small integers"  = c(charToRaw("BZh91AY&SY"), hx("01 02 03")),
  "lzma magic 5d 00 00 80 00: 93, 0, 0, {}, 0, 1, 2" = hx("5d 00 00 80 00 01 02"),
  "control: 30, then the same map"               = c(hx("1e 8b"), unlist(lapply(1:11, function(i) c(as.raw(i), as.raw(0xc3)))))
)
path <- tempfile(fileext = ".msgpack")
for (nm in names(cases)) {
  x <- cases[[nm]]; writeBin(x, path)
  cat("==", nm, "\n")
  cat("   valid sequence:", msgpack_validate(x, sequence = TRUE), "| objects in the raw vector:", length(msgpack_decode_seq(x)), "\n")
  r1 <- try1(withCallingHandlers(msgpack_read_seq(path), warning = function(w) { cat("   warning:", conditionMessage(w), "\n"); invokeRestart("muffleWarning") }))
  cat("   msgpack_read_seq(path):        ", substr(sig(r1), 1, 200), if (!inherits(r1, "caught")) sprintf(" [%d objects]", length(r1)), "\n")
  n <- 0; r2 <- try1(withCallingHandlers(msgpack_read_seq(path, each = function(v) n <<- n + 1), warning = function(w) invokeRestart("muffleWarning")))
  cat("   msgpack_read_seq(path, each =):", substr(sig(r2), 1, 200), "\n")
  con <- file(path, "rb", raw = TRUE); r3 <- try1(msgpack_read_seq(con)); close(con)
  cat("   through file(path, 'rb', raw = TRUE):", if (inherits(r3, "caught")) sig(r3) else sprintf("%d objects, identical to the raw vector: %s", length(r3), identical(r3, msgpack_decode_seq(x))), "\n")
}
