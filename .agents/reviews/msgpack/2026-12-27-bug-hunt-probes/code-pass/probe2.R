source("hdr.R")
# E: argument error call under read_seq(each =)
con <- rawConnection(as.raw(c(0x01, 0x02)))
show("stream arg error call", msgpack_read_seq(con, each = print, simplify = "bad"))
close(con)
# Stream build-phase fault offset: 1000 bins of 100 bytes (each 102 bytes on the wire), then "a\0"
one <- msgpack_encode(as.raw(rep(7, 100)))
pre <- rep(one, 1000)
bad <- as.raw(c(0xa2, 0x61, 0x00))
s <- c(pre, bad)
cat("stream offset of the bad str:", length(pre), "\n")
seen <- 0
con <- rawConnection(s)
e <- tryCatch(msgpack_read_seq(con, each = function(v) seen <<- seen + 1), error = function(e) e)
close(con)
cat("class:", class(e), "\noffset:", e$offset, " status:", e$status, " seen:", seen, "\n")
# The same as a check-phase fault (0xc1) for comparison
s2 <- c(pre, as.raw(0xc1))
seen <- 0
con <- rawConnection(s2)
e2 <- tryCatch(msgpack_read_seq(con, each = function(v) seen <<- seen + 1), error = function(e) e)
close(con)
cat("check-phase: offset:", e2$offset, " status:", e2$status, " seen:", seen, "\n")
# big_integers = "error" in stream
s3 <- c(pre, as.raw(c(0xcf, 0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff)))
con <- rawConnection(s3)
e3 <- tryCatch(msgpack_read_seq(con, each = function(v) NULL, big_integers = "error"), error = function(e) e)
close(con)
cat("bigint: offset:", e3$offset, " status:", e3$status, "\n")
# Unrepresentable on encode: message direction
show("bigint encode msg", msgpack_encode(msgpack_bigint("18446744073709551616")))
show("time encode msg", msgpack_encode(as.POSIXct(1e300, origin = "1970-01-01", tz = "UTC")))
