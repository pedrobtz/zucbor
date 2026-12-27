#' Read MessagePack from a file or connection
#'
#' Reads the input and decodes it as [msgpack_decode()] would. At most
#' `max_size + 1` bytes are ever read, so an oversized file or an endless
#' connection fails with `zumsgpack_size_limit` rather than exhausting
#' memory.
#'
#' A string with an `http`, `https`, `ftp`, `ftps` or `file` scheme is read
#' with [url()], any other string as a file path. A file's bytes are read as
#' they are, never decompressed, whatever they start with; pass [gzfile()]
#' for a compressed file. A connection that is not open is opened in `"rb"`
#' mode and closed afterwards; an open one must be binary, is read from its
#' current position, and is left open. A URL or file that does not exist or
#' cannot be opened fails with `zumsgpack_io_error`, whose message gives the
#' cause.
#'
#' @param file A file path, a URL, or a connection.
#' @param ... Arguments passed on to [msgpack_decode()]. They are checked
#'   before the input is opened, and any other argument is
#'   `zumsgpack_invalid_argument`.
#' @inheritParams msgpack_decode
#' @return As [msgpack_decode()].
#' @export
#' @examples
#' path <- tempfile(fileext = ".msgpack")
#' writeBin(as.raw(c(0x81, 0xa1, 0x61, 0x01)), path)
#' msgpack_read(path)
#' unlink(path)
msgpack_read <- function(file, ..., max_size = 64 * 1024^2) {
  call <- sys.call()
  opts <- zmp_read_options(..., .mode = zmp_mode[["one"]], .max_size = max_size, .call = call)
  zmp_decode_with(zmp_read_bounded(file, max_size, call), opts, call)
}

# The options msgpack_read() and msgpack_read_seq() pass on through `...`:
# msgpack_decode()'s, with its defaults and in its order, but max_size, the
# reader's own. They are checked before the input is opened, and with the
# user's call, which this function is given rather than finding (#70). An
# argument that is none of them is refused here, since R would otherwise
# refuse it against this function.
zmp_read_options <- function(simplify = c("preserve", "none"),
                             map_keys = c("auto", "map", "string"),
                             ext = c("convert", "keep"),
                             big_integers = c("bigint", "double", "error"),
                             duplicate_keys = FALSE, max_depth = 256L,
                             max_items = 1e6, ext_handlers = NULL,
                             data_frame = FALSE, max_cells = 1e7, ...,
                             .mode, .max_size, .call) {
  if (...length()) {
    arg <- c(...names(), "")[[1L]]
    if (is.na(arg) || !nzchar(arg)) {
      zmp_invalid_argument("...", "too many arguments: the options are msgpack_decode()'s.",
                           .call)
    }
    zmp_invalid_argument(arg, sprintf("unused argument `%s`: the options are msgpack_decode()'s.",
                                      arg), .call)
  }
  zmp_decode_options(.mode, simplify, map_keys, ext, big_integers, duplicate_keys,
                     max_depth, .max_size, max_items, ext_handlers, data_frame,
                     max_cells, .call)
}

# Reads at most max_size + 1 bytes: one past the limit is enough to know the
# input is too big, and nothing more is ever held (design section 10).
zmp_read_bounded <- function(file, max_size, call) {
  zmp_arg_limit(max_size, "max_size", 2^53, allow_inf = TRUE, call)
  input <- zu_open_input(file, what = "file", prefix = "zumsgpack",
                         abort = function(arg, message) zmp_invalid_argument(arg, message, call),
                         fail = function(message) zmp_abort("zumsgpack_io_error",
                           paste0("could not open input: ", message), call = call))
  if (input$close) on.exit(close(input$con), add = TRUE)
  chunk <- 65536L
  chunks <- list()
  total <- 0
  repeat {
    want <- if (is.finite(max_size)) min(chunk, max_size + 1 - total) else chunk
    b <- tryCatch(readBin(input$con, "raw", n = want),
                  error = function(e) zmp_abort("zumsgpack_io_error",
                    paste0("could not read input: ", conditionMessage(e)), call = call))
    if (length(b) == 0L) break
    chunks[[length(chunks) + 1L]] <- b
    total <- total + length(b)
    if (total > max_size) zmp_raise_fault(zmp_size_fault(max_size), call)
  }
  if (length(chunks) == 0L) raw() else unlist(chunks, use.names = FALSE)
}
