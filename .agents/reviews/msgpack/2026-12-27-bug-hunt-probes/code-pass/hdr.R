.libPaths(c("<W>/lib", .libPaths()))
suppressMessages(library(zumsgpack))
hex <- function(r) paste(sprintf("%02x", as.integer(r)), collapse = " ")
show <- function(label, expr) {
  r <- tryCatch(expr, error = function(e) paste("ERROR", paste(class(e), collapse = "/"), conditionMessage(e), "| call:", deparse(conditionCall(e))[1]))
  cat("==", label, "\n"); print(r)
}
