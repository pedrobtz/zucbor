source("common.R")
L <- read.table("p06_cases.txt", colClasses = "character", col.names = c("bytes", "want", "dec"))
bad <- 0
for (i in seq_len(nrow(L))) {
  got <- msgpack_decode(hx(L$bytes[i]), big_integers = "double")
  g <- paste(sprintf("%02x", as.integer(writeBin(got, raw(), endian = "big"))), collapse = "")
  # the same value as an array element (staged path) must agree with the scalar path
  got2 <- msgpack_decode(c(as.raw(0x92), hx(L$bytes[i]), as.raw(0x01)), big_integers = "double")[1]
  if (g != L$want[i] || !identical(unclass(got2), unclass(got))) {
    bad <- bad + 1
    if (bad <= 12) cat(sprintf("MISMATCH %s: wire %s got %.0f want %.0f (array elt %.0f)\n", L$dec[i], L$bytes[i], got, readBin(hx(L$want[i]), "double", endian = "big"), got2))
  }
}
cat(sprintf("%d of %d differ from the nearest double\n", bad, nrow(L)))
