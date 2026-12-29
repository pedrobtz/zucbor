source("hdr.R")
setClass("Num", contains = "numeric")
show("S4 containing numeric", hex(msgpack_encode(new("Num", c(1.5, 2)))))
setClass("P", representation(x = "numeric"))
show("plain S4", msgpack_encode(new("P", x = 1)))
show("complex NA", msgpack_encode(NA_complex_))
# c() and rep() on bigints
b <- msgpack_bigint(c("18446744073709551615"))
show("c(bigint, bigint) class", class(c(b, b)))
show("c(bigint) encoded", hex(msgpack_encode(c(b, b))))
show("rep(bigint) encoded", hex(msgpack_encode(rep(b, 2))))
# as.numeric dispatch
show("as.numeric method dispatched?", { trace_called <- FALSE; as.numeric(b) })
show("methods", utils::getS3method("as.numeric", "msgpack_bigint", optional = TRUE) |> is.null())
