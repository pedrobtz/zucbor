# Does file(path, raw = TRUE) avoid the compression sniffing that zu_open_input()'s file(path) triggers?
p <- tempfile(); writeBin(as.raw(c(0xfd, 0x37, 0x7a, 0x58, 0x5a, 0x00, 0x01)), p)
con <- file(p); cat("file(p):            class", summary(con)$class, "; "); open(con, "rb"); b <- suppressWarnings(readBin(con, "raw", 100)); close(con); cat("bytes read:", length(b), "\n")
con <- file(p, raw = TRUE); cat("file(p, raw = TRUE): class", summary(con)$class, "; "); open(con, "rb"); b <- readBin(con, "raw", 100); close(con); cat("bytes read:", length(b), "\n")
con <- file(p, "rb"); cat("file(p, 'rb'):       class", summary(con)$class, "; "); b <- readBin(con, "raw", 100); close(con); cat("bytes read:", length(b), "\n")
