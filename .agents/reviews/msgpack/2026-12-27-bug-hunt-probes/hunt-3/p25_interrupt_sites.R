source("common.R")
lat <- function(label, expr_fun, limit = 0.2) {
  full <- system.time(expr_fun())[[3]]
  t0 <- proc.time()[[3]]
  r <- tryCatch({ setTimeLimit(elapsed = limit, transient = TRUE); expr_fun(); "ran to the end" }, error = function(e) if (grepl("time limit", conditionMessage(e))) "interrupted" else paste("error:", conditionMessage(e)))
  setTimeLimit()
  cat(sprintf("%-58s full run %5.2fs; under a %.1fs limit: %-15s after %5.2fs\n", label, full, limit, r, proc.time()[[3]] - t0))
}
set.seed(1)
big_num <- runif(6e7)                                             # one flat vector
big_list <- as.list(1:1.2e7)
big_named <- setNames(as.list(seq_len(3e6)), sprintf("k%08d", sample.int(3e6)))
big_map <- msgpack_map(as.list(sample.int(1.5e6)), as.list(seq_len(1.5e6)))
big_df <- data.frame(a = runif(3e6), b = sample(letters, 3e6, TRUE), c = seq_len(3e6))
big_chr <- rep(c("alpha", "beta", "gamma"), 1e7)
lat("encode: double vector, 6e7", function() msgpack_encode(big_num))
lat("encode: list of 1.2e7 integers", function() msgpack_encode(big_list))
lat("encode: named list, 3e6 shuffled names (sort)", function() msgpack_encode(big_named))
lat("encode: msgpack_map, 1.5e6 integer keys (key buffers)", function() msgpack_encode(big_map))
lat("encode: data frame, 3e6 rows x 3", function() msgpack_encode(big_df))
lat("encode: character vector, 3e7", function() msgpack_encode(big_chr))
lat("encode_seq: 1.2e7 values", function() msgpack_encode_seq(big_list))
b_num <- msgpack_encode(big_num); b_list <- msgpack_encode(big_list); b_named <- msgpack_encode(big_named); b_map <- msgpack_encode(big_map); b_df <- msgpack_encode(big_df); b_chr <- msgpack_encode(big_chr)
lat("decode: the double vector", function() msgpack_decode(b_num, max_items = Inf, max_size = Inf))
lat("decode: the integer list", function() msgpack_decode(b_list, max_items = Inf, max_size = Inf))
lat("decode: the 3e6-name map", function() msgpack_decode(b_named, max_items = Inf, max_size = Inf))
lat("decode: the integer-key map", function() msgpack_decode(b_map, max_items = Inf, max_size = Inf))
lat("decode: the rows, data_frame = TRUE", function() msgpack_decode(b_df, max_items = Inf, max_size = Inf, max_cells = Inf, data_frame = TRUE))
lat("decode: the character vector", function() msgpack_decode(b_chr, max_items = Inf, max_size = Inf))
