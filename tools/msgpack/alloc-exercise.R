# The workload alloc-failure.yaml runs once per failed allocation (roadmap
# Stage 9): encode, validate, decode, decode a prefix and a sequence, and
# read a stream, on small inputs, with base R and the installed package. A
# failed allocation must end in R's allocation error or zumsgpack's own
# ("not enough memory for the encoding", zubin's buffer failing to grow),
# never in a crash; and a run that absorbed one must still get every answer
# right, which the stopifnot() calls check.
#
#   Rscript tools/msgpack/alloc-exercise.R
library(zucbor)

# Keys in the order the encoder sorts them (design section 8), so the
# decoded value is identical to it.
v <- list(
  b = seq_len(2000) / 4,
  i = 1:3,
  l = list(TRUE, NULL, list(x = 1L)),
  n = c(1.5, -2, 2^40),
  r = as.raw(0:15),
  s = c("a", "\u00e9t\u00e9", NA),
  t = structure(c(0, 1.25), class = c("POSIXct", "POSIXt"), tzone = "UTC")
)
x <- msgpack_encode(v)
stopifnot(msgpack_validate(x))
stopifnot(identical(msgpack_decode(x), v))

p <- msgpack_decode_prefix(c(x, as.raw(0xc1)))
stopifnot(identical(p$value, v), p$consumed == length(x))

s <- msgpack_encode_seq(list(1L, "two", v))
stopifnot(identical(msgpack_decode_seq(s), list(1L, "two", v)))

got <- list()
con <- rawConnection(s)
msgpack_read_seq(con, each = function(value) got[[length(got) + 1L]] <<- value)
close(con)
stopifnot(identical(got, list(1L, "two", v)))
cat("alloc-exercise: every answer right\n")
