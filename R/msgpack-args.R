# Argument checks shared by every entry point. A limit is a security
# property: one silently replaced by a default, or truncated from a
# fraction, is a limit the caller did not set (design section 12).

zmp_arg_raw <- function(x, arg = "x", call = NULL) {
  if (!is.raw(x)) {
    zmp_invalid_argument(
      arg,
      sprintf(
        "`%s` must be a raw vector, not %s; MessagePack is bytes.",
        arg,
        zmp_describe(x)
      ),
      call
    )
  }
  invisible(x)
}

zmp_arg_flag <- function(x, arg, call = NULL) {
  if (!is.logical(x) || length(x) != 1L || is.na(x)) {
    zmp_invalid_argument(arg, sprintf("`%s` must be TRUE or FALSE.", arg), call)
  }
  invisible(x)
}

# A positive whole number no larger than `max`, or Inf where `allow_inf`.
# `max` is the largest finite value C can take exactly. A classed number is
# refused: an integer64 (bit64) is a double holding the integer's bits, and
# its methods, not R's arithmetic, give its value (#66).
zmp_arg_limit <- function(x, arg, max, allow_inf, call = NULL) {
  ok <- is.numeric(x) &&
    !is.object(x) &&
    length(x) == 1L &&
    !is.na(x) &&
    x >= 1 &&
    (is.infinite(x) && allow_inf || is.finite(x) && x == trunc(x) && x <= max)
  if (!ok) {
    range <- if (allow_inf) {
      sprintf(
        "a whole number from 1 to %s, or Inf",
        format(max, scientific = FALSE)
      )
    } else {
      sprintf("a whole number from 1 to %s", format(max, scientific = FALSE))
    }
    if (is.object(x)) {
      range <- paste0(range, ", not an object of class ", class(x)[[1L]])
    }
    zmp_invalid_argument(arg, sprintf("`%s` must be %s.", arg, range), call)
  }
  invisible(x)
}

# The 0-based code of a choice, the way C reads it. The default is the whole
# choice vector, as with match.arg(); anything else must be one of them.
zmp_arg_choice <- function(x, arg, choices, call = NULL) {
  if (identical(x, choices)) {
    return(0L)
  }
  if (!is.character(x) || length(x) != 1L || is.na(x) || !x %in% choices) {
    zmp_invalid_argument(
      arg,
      sprintf(
        "`%s` must be one of %s.",
        arg,
        paste0('"', choices, '"', collapse = ", ")
      ),
      call
    )
  }
  match(x, choices) - 1L
}

zmp_arg_limits <- function(max_depth, max_size, max_items, call = NULL) {
  zmp_arg_limit(
    max_depth,
    "max_depth",
    zmp_max_depth_cap(),
    allow_inf = FALSE,
    call
  )
  zmp_arg_limit(max_size, "max_size", 2^53, allow_inf = TRUE, call)
  zmp_arg_limit(max_items, "max_items", 2^53, allow_inf = TRUE, call)
}

zmp_max_depth_cap <- function() 1023L

# What x is, for a message: "NULL", "a double vector", "an integer
# vector", "a list", or "an object of type environment".
zmp_describe <- function(x) {
  type <- typeof(x)
  if (is.null(x)) {
    return("NULL")
  }
  if (type == "list") {
    return("a list")
  }
  if (!is.atomic(x)) {
    return(sprintf("an object of type %s", type))
  }
  sprintf("%s %s vector", if (grepl("^[aeiou]", type)) "an" else "a", type)
}

# Check modes, as src/zmp_check.h numbers them.
zmp_mode <- c(one = 0L, seq = 1L, prefix = 2L, stream = 3L)

# Whether a limit is small enough to state in an error message as it is:
# at most 1000.
zmp_limit_is_small <- function(x) {
  if (!is.numeric(x)) {
    stop("`x` must be numeric, not ", class(x)[[1L]], ".", call. = FALSE)
  }
  x <= 1000
}
