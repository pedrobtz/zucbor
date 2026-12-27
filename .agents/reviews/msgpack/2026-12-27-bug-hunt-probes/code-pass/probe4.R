source("hdr.R")
con <- fifo("ff", "rb", blocking = FALSE)
Sys.sleep(0.3)
seen <- list()
r <- tryCatch(msgpack_read_seq(con, each = function(v) seen[[length(seen) + 1]] <<- v),
              error = function(e) paste("ERROR", class(e)[1], conditionMessage(e)))
print(r); str(seen)
close(con)
