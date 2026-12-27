source("common.R")
# H3 pairlist to encode_seq
show("encode_seq(pairlist(1,2))", msgpack_encode_seq(pairlist(1, 2)))
show("encode(pairlist(a=1))", msgpack_encode(pairlist(a = 1)))
# H4 zero-row df at max_depth 1
show("data.frame() md=1", msgpack_encode(data.frame(), max_depth = 1))
show("data.frame(a=integer()) md=1", msgpack_encode(data.frame(a = integer()), max_depth = 1))
show("data.frame(a=integer()) md=2", msgpack_encode(data.frame(a = integer()), max_depth = 2))
show("list() md=1", msgpack_encode(list(), max_depth = 1))
# H2 nested df column
df <- data.frame(a = 1:2); df$b <- data.frame(x = c(10L, 20L), y = c(30L, 40L))
show("df with df column 2x2", msgpack_encode(df))
df3 <- data.frame(a = 1:3); df3$b <- data.frame(x = 1:3, y = 4:6)
show("df with df column 3 rows 2 cols", msgpack_encode(df3))
df3$b <- data.frame(x = 1:3, y = 4:6, z = 7:9)
show("df with df column 3x3", msgpack_encode(df3))
# H6 classed atomic col in df with method
as_msgpack.celsius <- function(x, ...) paste0(unclass(x), "C")
registerS3method("as_msgpack", "celsius", as_msgpack.celsius)
tc <- structure(c(20, 21), class = "celsius")
show("list(t=celsius)", msgpack_encode(list(t = tc)))
d <- data.frame(id = 1:2); d$t <- tc
show("df(t=celsius)", msgpack_encode(d))
show("list(celsius scalar, x2)", msgpack_encode(list(tc[1], tc[2])))
