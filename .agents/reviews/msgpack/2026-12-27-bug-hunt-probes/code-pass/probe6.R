source("hdr.R")
args <- commandArgs(TRUE)
b <- c(as.raw(0xdd), as.raw(c(0x00, 0x0d, 0xbb, 0xa0)), as.raw(rep(1L, 9e5)))  # array 32 of 5e6 fixints
if (args[1] == "annotate") { t0 <- Sys.time(); a <- msgpack_annotate(b); cat(length(a), "lines", format(Sys.time() - t0), "\n") } else cat(length(b), "bytes\n")
