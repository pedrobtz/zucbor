source("common.R")
py <- function(b) { f <- tempfile(); writeBin(b, f); system2("./venv/bin/python", c("-c", shQuote("import sys, msgpack; print(msgpack.unpackb(open(sys.argv[1],'rb').read(), raw=False, strict_map_key=False, timestamp=3))"), f), stdout = TRUE) }
cat("--- a data frame column that is itself a data frame (what jsonlite::fromJSON() returns for nested objects)\n")
df <- data.frame(id = 1:2); df$pos <- data.frame(x = c(10L, 20L), y = c(30L, 40L))
print(df)
b <- msgpack_encode(df); cat("bytes :", hex(b), "\nPython:", py(b), "\n")
cat("want  : [{'id': 1, 'pos': {'x': 10, 'y': 30}}, {'id': 2, 'pos': {'x': 20, 'y': 40}}]  (row i of pos belongs to row i)\n")
if (requireNamespace("jsonlite", quietly = TRUE)) {
  j <- '[{"id":1,"pos":{"x":10,"y":30}},{"id":2,"pos":{"x":20,"y":40}}]'
  d <- jsonlite::fromJSON(j); cat("jsonlite::fromJSON(j) -> str:\n"); str(d)
  cat("msgpack_encode(fromJSON(j)) read by Python:", py(msgpack_encode(d)), "\n")
  cat("jsonlite::toJSON(fromJSON(j))              :", as.character(jsonlite::toJSON(d)), "\n")
  j3 <- '[{"id":1,"pos":{"x":10,"y":30}},{"id":2,"pos":{"x":20,"y":40}},{"id":3,"pos":{"x":50,"y":60}}]'
  cat("3 rows, 2 inner columns:", try_enc(msgpack_encode(jsonlite::fromJSON(j3))), "\n")
}
cat("--- first column decides the row count\n")
cat("df whose first column is a 3-column df of 2 rows, second column 1:3 ->", tryCatch(py(msgpack_encode(structure(list(pos = data.frame(x = 1:2, y = 3:4, z = 5:6), id = 1:3), class = "data.frame", row.names = 1:2))), error = function(e) conditionMessage(e)), "\n")
cat("--- a POSIXlt column (a list of 11 fields)\n")
lt <- as.POSIXlt(c(0, 86400), origin = "1970-01-01", tz = "UTC")
d3 <- data.frame(id = 1:2); d3$when <- lt
cat("class of column:", class(d3$when), " ->", try_enc(msgpack_encode(d3)), "\n")
d11 <- data.frame(id = 1:11); d11$when <- as.POSIXlt(seq(0, by = 86400, length.out = 11), origin = "1970-01-01", tz = "UTC")
r <- tryCatch(py(msgpack_encode(d11)), error = function(e) paste("ERR", conditionMessage(e))); cat("11 rows with a POSIXlt column ->", substr(r, 1, 300), "\n")
cat("--- other columns\n")
d <- data.frame(id = 1:2)
for (col in list(raw = as.raw(1:2), complex = c(1i, 2i), difftime = as.difftime(c(1, 2), units = "hours"), Date = as.Date(c("1970-01-02", NA)), factor = factor(c("a", NA)), bigint = msgpack_bigint(c("18446744073709551615", "1")),
                 list_of_df = I(list(data.frame(q = 1L), data.frame(q = 2:3))), matrix = matrix(1:4, 2), table1d = table(c("a", "b")), AsIs_chr = I(c("x", "y")), names_on_col = c(p = 1.5, q = 2.5), numver = numeric_version(c("1.2", "3.4")))) {
  dd <- d; dd$c <- col; nm <- class(col)[1]
  cat(sprintf("column %-16s -> %s\n", nm, { s <- try_enc(msgpack_encode(dd)); if (startsWith(s, "ERR")) s else paste(py(msgpack_encode(dd)), collapse = "") }))
}
cat("dup column names ->", try_enc(msgpack_encode(structure(list(a = 1:2, a = 3:4), class = "data.frame", row.names = 1:2))), "\n")
cat("empty column name ->", try_enc(msgpack_encode(structure(list(a = 1:2, 3:4), names = c("a", ""), class = "data.frame", row.names = 1:2))), "\n")
cat("NA column name ->", try_enc(msgpack_encode(structure(list(a = 1:2, 3:4), names = c("a", NA), class = "data.frame", row.names = 1:2))), "\n")
cat("df, 1 row x 20 cols sorted keys ->", py(msgpack_encode(as.data.frame(setNames(as.list(1:20), sprintf("c%02d", 20:1))))), "\n")
