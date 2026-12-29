source("hdr.R")
args <- commandArgs(TRUE)
b <- msgpack_encode(as.raw(rep(1:255, length.out = 2e7)))
if (args[1] == "annotate") { a <- msgpack_annotate(b); cat(length(a), "lines\n") } else cat(length(b), "bytes\n")
