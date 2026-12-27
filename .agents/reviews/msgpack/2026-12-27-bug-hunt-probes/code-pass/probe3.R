source("hdr.R")
f <- factor(c("a", NA), exclude = NULL)
show("factor NA level levels", levels(f))
show("factor NA level", hex(msgpack_encode(f)))
show("factor NA level decoded", msgpack_decode(msgpack_encode(f)))
# encoder interrupt
x <- runif(3e7)
t0 <- Sys.time()
r <- tryCatch({ setTimeLimit(elapsed = 0.05, transient = TRUE); msgpack_encode(x); "completed" },
              error = function(e) paste("interrupted:", conditionMessage(e)), finally = setTimeLimit())
cat("encode 3e7 doubles:", r, format(Sys.time() - t0), "\n")
b <- msgpack_encode(x)
t0 <- Sys.time()
r <- tryCatch({ setTimeLimit(elapsed = 0.05, transient = TRUE); msgpack_decode(b); "completed" },
              error = function(e) paste("interrupted:", conditionMessage(e)), finally = setTimeLimit())
cat("decode same:", r, format(Sys.time() - t0), "\n")
# timestamps as keys: ts32(1) and ts64(1, 0 ns)
k <- as.raw(c(0x82, 0xd6, 0xff, 0,0,0,1, 0x01, 0xd7, 0xff, 0,0,0,0,0,0,0,1, 0x02))
show("ts keys validate", msgpack_validate(k))
m <- msgpack_decode(k)
show("ts keys decoded", unclass(m)$keys)
show("ts keys re-encode", msgpack_encode(m))
# empty str key under map_keys = "string"
show("empty key string mode", msgpack_decode(as.raw(c(0x81, 0xa0, 0x01)), map_keys = "string"))
# [{}, {}] as data frame
show("df of empty maps", msgpack_decode(as.raw(c(0x92, 0x80, 0x80)), data_frame = TRUE))
# int 1 vs float 1.0 keys: decode then re-encode
k2 <- as.raw(c(0x82, 0x01, 0x01, 0xcb, 0x3f,0xf0,0,0,0,0,0,0, 0x02))
show("int/float keys re-encode", msgpack_encode(msgpack_decode(k2)))
