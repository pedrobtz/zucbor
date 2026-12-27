.libPaths(c("<W>/lib", .libPaths()))
library(zumsgpack)
hex <- function(r) paste(sprintf("%02x", as.integer(r)), collapse = " ")
show <- function(label, expr) {
  r <- tryCatch(expr, error = function(e) paste("ERROR", paste(class(e), collapse = "/"), conditionMessage(e), "| call:", deparse(conditionCall(e))[1]))
  cat("==", label, "\n"); print(r)
}
# B: nested data frame column, 2x2
df <- data.frame(id = 1:2)
df$inner <- data.frame(a = 1:2, b = 3:4)
show("nested df bytes", hex(msgpack_encode(df)))
show("nested df decoded", str(msgpack_decode(msgpack_encode(df))))
# nested df with ncol != nrow
df3 <- data.frame(id = 1:3); df3$inner <- data.frame(a = 1:3, b = 4:6)
show("nested df 3 rows", msgpack_encode(df3))
# POSIXlt column with 11 rows
d11 <- data.frame(id = 1:11)
d11$t <- as.POSIXlt(as.POSIXct(0:10, origin = "1970-01-01", tz = "UTC"), tz = "UTC")
show("POSIXlt col class", class(d11$t))
show("POSIXlt col 11 rows", str(msgpack_decode(msgpack_encode(d11))[[1]]))
d3 <- data.frame(id = 1:3); d3$t <- as.POSIXlt(as.POSIXct(0:2, origin = "1970-01-01", tz = "UTC"), tz = "UTC")
show("POSIXlt col 3 rows", msgpack_encode(d3))
show("POSIXlt top", msgpack_encode(as.POSIXlt(Sys.time())))
# C: as_msgpack on a data frame column class
as_msgpack.money <- function(x, ...) paste0(unclass(x), " EUR")
registerS3method("as_msgpack", "money", as_msgpack.money)
m <- structure(c(1.5, 2), class = "money")
show("money top", msgpack_decode(msgpack_encode(m)))
show("money in list", msgpack_decode(msgpack_encode(list(a = m))))
dm <- data.frame(id = 1:2); dm$price <- m
show("money in df col", msgpack_decode(msgpack_encode(dm)))
