source("<W>/hunt-1/common.R")
res <- function(expr) { r <- tr(expr); if (r$ok) paste0("ok: ", paste(capture.output(dput(r$v)), collapse = "")) else paste0("ERR<", class(r$e)[1], "> ", conditionMessage(r$e)) }
wr <- function(bytes) { p <- tempfile(fileext = ".msgpack"); writeBin(bytes, p); p }
all_routes <- function(label, bytes) {
  p <- wr(bytes)
  cat("\n--", label, ": bytes", hex(bytes), "\n")
  cat("  decode_seq(raw)        :", res(msgpack_decode_seq(bytes)), "\n")
  cat("  read_seq(path)         :", res(msgpack_read_seq(p)), "\n")
  cat("  read_seq(path, each)   :", res({ acc <- list(); n <- msgpack_read_seq(p, each = function(v) acc[[length(acc) + 1]] <<- v); list(n = n, acc = acc) }), "\n")
  cat("  read_seq(file(path))   :", res(msgpack_read_seq(file(p))), "\n")
  cat("  read_seq(open rb con)  :", res(local({ con <- file(p, "rb"); on.exit(close(con)); msgpack_read_seq(con) })), "\n")
  cat("  read_seq(file:// URL)  :", res(msgpack_read_seq(paste0("file://", p))), "\n")
  cat("  read(path)             :", res(msgpack_read(p)), "\n")
  cat("  summary(file(p))$class :", { con <- file(p); cl <- summary(con)$class; try(close(con), silent = TRUE); cl }, "\n")
}
# MessagePack sequences whose first bytes are a compression magic number
all_routes("fixint 31, fixmap(11)... gzip magic 1f 8b", c(unhex("1f8b"), as.raw(rep(c(0x01, 0x02), 11))))      # 31, {1:2 x11 dup} -> use distinct keys
all_routes("gzip magic, distinct keys", c(unhex("1f8b"), as.raw(as.vector(rbind(1:11, 1:11)))))
all_routes("'BZh' = 66, 90, 104, then ints", unhex("425a680102030405"))
all_routes("xz magic fd 37 7a 58 5a = -3,55,122,88,90", unhex("fd377a585a0001"))
all_routes("lzma 5d 00 00 80 00 = 93,0,0,{},0", unhex("5d00008000"))
all_routes("zstd 28 b5 2f fd", c(unhex("28"), unhex("b52ffd"), unhex("01")))
all_routes("control: 1e 8b ...", c(unhex("1e8b"), as.raw(as.vector(rbind(1:11, 1:11)))))
# a real gzip file: is it transparently decompressed?
p <- tempfile(fileext = ".msgpack.gz"); con <- gzfile(p, "wb"); writeBin(unhex("93010203"), con); close(con)
cat("\n-- real gzip of [1,2,3]: read(path):", res(msgpack_read(p)), "\n   read(file://):", res(msgpack_read(paste0("file://", p))), "\n   read(file(p,'rb')):", res(local({ con <- file(p, "rb"); on.exit(close(con)); msgpack_read(con) })), "\n")
