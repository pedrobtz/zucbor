#' Read a sequence of MessagePack objects
#'
#' Reads objects written back to back with no framing, as MessagePack
#' streams are: Fluentd's forward protocol, neovim's RPC, Python's
#' `msgpack.Unpacker`. A sequence has no marker of its own, so the caller
#' says that this is one.
#'
#' Without `each`, the whole input is read, at most `max_size + 1` bytes of
#' it, and decoded as [msgpack_decode_seq()] would: a list with one element
#' per object.
#'
#' With `each`, a function of one argument, the input is read in blocks
#' and each object is checked whole, decoded and passed to `each`; nothing
#' accumulates, and the call returns the number of objects read. Memory is
#' then bounded by the largest object, not the stream: `max_size` and
#' `max_items` apply to each object on its own. An object is never decoded
#' before all of it has been checked, so `each` never sees part of one. A
#' malformed object, or one R cannot hold, stops the read with a classed
#' condition whose `offset` is its position in the stream, and an
#' extension handler's error stops it too, each once every object before
#' it has been passed on. The stream ending inside an object is
#' `zumsgpack_parse_error` at that object's offset. An error raised by
#' `each` itself propagates unchanged.
#'
#' An object reaches `each` once the read that completes it returns. Each
#' read asks for 65,536 bytes, or for as many as are already held of an
#' object not yet complete if that is more. On a blocking connection a
#' read returns when that many bytes have arrived or the input has ended,
#' so an object can wait for bytes sent after it: a peer that sends a
#' request and waits for the answer waits until it has sent 64 KiB more or
#' closed the connection. On a non-blocking connection, which
#' [socketConnection()] opens by default, a read returns the bytes that
#' have arrived, and one that finds none waits for more, as for
#' [msgpack_read()]; each object then reaches `each` soon after its last
#' byte arrives. A blocking connection's own `timeout`, expiring between
#' two objects, ends the read as if the peer had closed it (#99).
#'
#' @param file A file path, a URL, or a connection.
#' @param ... Arguments passed on to [msgpack_decode_seq()]: `simplify`,
#'   `map_keys`, `ext`, `big_integers`, `duplicate_keys`, `max_depth`,
#'   `max_items`, `ext_handlers`, `data_frame` and `max_cells`. They are
#'   checked before the input is opened, and any other argument is
#'   `zumsgpack_invalid_argument`.
#' @param each `NULL`, or a function called with each object in turn.
#' @inheritParams msgpack_decode
#' @return Without `each`, a list of the objects; with it, the number of
#'   objects read, invisibly.
#' @seealso [msgpack_read()], [msgpack_decode_seq()],
#'   [msgpack_decode_prefix()].
#' @export
#' @examples
#' path <- tempfile(fileext = ".msgpack")
#' writeBin(msgpack_encode_seq(list(list(tag = "a", n = 1L),
#'                                  list(tag = "b", n = 2L))), path)
#' msgpack_read_seq(path)
#'
#' # One object at a time, in memory bounded by the largest; `each` adds to
#' # a total kept in local(), not in the global environment.
#' local({
#'   total <- 0
#'   msgpack_read_seq(path, each = function(x) total <<- total + x$n)
#'   total
#' })
#' unlink(path)
msgpack_read_seq <- function(file, ..., each = NULL, max_size = 64 * 1024^2) {
  call <- sys.call()
  if (!is.null(each) && !is.function(each)) {
    zmp_invalid_argument(
      "each",
      "`each` must be NULL or a function of one argument.",
      call
    )
  }
  mode <- if (is.null(each)) zmp_mode[["seq"]] else zmp_mode[["stream"]]
  opts <- zmp_read_options(
    ...,
    .mode = mode,
    .max_size = max_size,
    .call = call
  )
  if (is.null(each)) {
    return(zmp_decode_with(zmp_read_bounded(file, max_size, call), opts, call))
  }
  input <- zmp_open_input(
    file,
    what = "file",
    prefix = "zumsgpack",
    abort = function(arg, message) zmp_invalid_argument(arg, message, call),
    fail = function(message) {
      zmp_abort(
        "zumsgpack_io_error",
        paste0("could not open input: ", message),
        call = call
      )
    }
  )
  if (input$close) {
    on.exit(close(input$con), add = TRUE)
  }
  invisible(zmp_read_stream(input$con, each, opts, call))
}

# The stream reader: blocks from con, the check in stream mode over the
# unconsumed tail plus each new block, every complete object built and
# passed to each(), the rest kept for the next block. Each read is at least
# as long as the tail already held, so an object larger than a block is
# re-checked a logarithmic number of times, not once per block: the work
# stays linear in its size. The check holds each object to max_size, so an
# object longer than that is refused whether it arrived in one block or in
# many (#35), and the tail it leaves is never longer. `opts` are
# zmp_read_options()'s in stream mode, max_size among them. `chunk` is for
# tests, which feed the stream in blocks of a few bytes.
zmp_read_stream <- function(con, each, opts, call, chunk = 65536L) {
  tail <- raw()
  offset <- 0 # stream position of tail[1]
  n <- 0
  repeat {
    want <- max(chunk, length(tail))
    b <- zmp_read_block(con, want, call)
    eof <- length(b) == 0L
    if (!eof) {
      tail <- c(tail, b)
    }
    # tail is empty only when this read found nothing: the end.
    if (length(tail) == 0L) {
      break
    }
    res <- .Call(
      zmp_decode_raw,
      tail,
      opts$codes,
      opts$limits,
      call,
      opts$handlers
    )
    # A fault, the check's or the build's, or a handler's error comes with
    # the complete objects before it, which each sees first; the fault's
    # offset is then counted from the start of the stream (#46, #51).
    for (v in res[[2L]]) {
      each(v)
      n <- n + 1
    }
    if (!is.null(res[[1L]])) {
      fault <- res[[1L]]
      fault$offset <- fault$offset + offset
      zmp_raise_fault(fault, call)
    }
    if (!is.null(res[[4L]])) {
      stop(res[[4L]])
    }
    consumed <- res[[3L]]
    if (consumed > 0) {
      tail <- tail[-seq_len(consumed)]
      offset <- offset + consumed
    }
    if (eof) {
      if (length(tail)) {
        zmp_raise_fault(
          structure(
            list(
              status = "ZMP_ERR_TRUNCATED",
              detail = "the stream ends inside an object",
              offset = offset,
              limit = NA_character_,
              limit_value = NA_real_
            ),
            class = "zmp_fault"
          ),
          call
        )
      }
      break
    }
  }
  n
}
