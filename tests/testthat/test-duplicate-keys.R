test_that("duplicate keys are refused by default and accepted on request", {
  x <- hex_raw("a2 01 00 01 00")        # {1: 0, 1: 0}
  expect_false(cbor_validate(x))
  expect_true(cbor_validate(x, duplicate_keys = TRUE))
})

test_that("the offset is the second occurrence", {
  e <- dup_error("a3 61 61 00 61 62 00 61 61 00")   # {"a": 0, "b": 0, "a": 0}
  expect_identical(e$offset, 7)
  expect_identical(e$status, "ZU_ERR_DUPLICATE_KEY")
})

test_that("integers are compared by value, whatever their width", {
  dup_error("a2 01 00 18 01 00")                    # 1 and 1 in two bytes
  dup_error("a2 01 00 1b 00 00 00 00 00 00 00 01 00")
  dup_error("a2 20 00 38 00 00")                    # -1 twice
  expect_true(cbor_validate(hex_raw("a2 01 00 21 00")))   # 1 and -2
  expect_true(cbor_validate(hex_raw("a2 00 00 20 00")))   # 0 and -1
})

test_that("strings are compared by content, chunked or not", {
  dup_error("a2 61 61 00 7f 61 61 ff 00")           # "a" and (_ "a")
  dup_error("a2 62 61 62 00 7f 61 61 61 62 ff 00")  # "ab" and (_ "a", "b")
  dup_error("a2 41 01 00 5f 41 01 ff 00")           # h'01' twice
  expect_true(cbor_validate(hex_raw("a2 61 61 00 41 61 00")))   # "a" and h'61'
  expect_true(cbor_validate(hex_raw("a2 61 61 00 62 61 61 00")))
  expect_true(cbor_validate(hex_raw("a2 60 00 40 00")))         # "" and h''
})

test_that("floats are compared by value, whatever their width", {
  dup_error("a2 f9 3c 00 00 fb 3f f0 00 00 00 00 00 00 00")      # 1.0 half and double
  dup_error("a2 fa 3f c0 00 00 00 f9 3e 00 00")                  # 1.5 single and half
  dup_error("a2 f9 7e 00 00 fb 7f f8 00 00 00 00 00 01 00")      # NaN and NaN
  expect_true(cbor_validate(hex_raw("a2 f9 00 00 00 f9 80 00 00")))   # 0.0 and -0.0
  expect_true(cbor_validate(hex_raw("a2 01 00 f9 3c 00 00")))         # 1 and 1.0
})

test_that("simple values, booleans, null and undefined are distinct keys", {
  dup_error("a2 f5 00 f5 00")
  dup_error("a2 f6 00 f6 00")
  dup_error("a2 f0 00 f0 00")
  expect_true(cbor_validate(hex_raw("a4 f4 00 f5 00 f6 00 f7 00")))
})

test_that("array, map and tagged keys are compared by their encoding", {
  dup_error("a2 82 01 02 00 82 01 02 00")
  dup_error("a2 a1 01 02 00 a1 01 02 00")
  dup_error("a2 c1 00 00 c1 00 00")
  expect_true(cbor_validate(hex_raw("a2 82 01 02 00 82 02 01 00")))
  expect_true(cbor_validate(hex_raw("a2 c1 00 00 c1 01 00")))
  # Equal in value, encoded differently: not detected by the walk.
  # deterministic = TRUE refuses the longer encoding, and the decoders
  # refuse the keys once built (#74; design section 6.5).
  x <- hex_raw("a2 81 01 00 81 18 01 00")
  expect_true(cbor_validate(x))
  expect_error(cbor_validate(x, deterministic = TRUE, error = TRUE),
               class = "zucbor_deterministic_error")
})

test_that("keys are checked per map, including nested maps", {
  expect_true(cbor_validate(hex_raw("a2 01 a1 01 00 02 a1 01 00")))  # {1: {1: 0}, 2: {1: 0}}
  dup_error("a1 01 a2 02 00 02 00")                                   # {1: {2: 0, 2: 0}}
  dup_error("a2 01 a1 02 00 01 00")                                   # outer 1 twice
  dup_error("81 a2 61 78 00 61 78 00")                                # inside an array
})

test_that("a map with many keys is checked in n log n", {
  n <- 20000L
  keys <- lapply(seq_len(n) - 1L, function(i) c(as.raw(0x19), as.raw(i %/% 256L), as.raw(i %% 256L), as.raw(0x00)))
  body <- unlist(keys)
  x <- c(as.raw(c(0xb9, n %/% 256L, n %% 256L)), body)
  expect_true(cbor_validate(x))
  x2 <- c(as.raw(c(0xb9, n %/% 256L, n %% 256L)), body[-(1:4)], as.raw(c(0x19, 0x00, 0x05, 0x00)))
  expect_false(cbor_validate(x2))
})

test_that("keys that convert to the same R value are refused (#74)", {
  conv_error <- function(hex, ...) {
    x <- hex_raw(hex)
    # The walk compares these by their encoding, so validation passes ...
    expect_true(cbor_validate(x, ...), info = hex)
    # ... but the build would make two indistinguishable keys.
    e <- expect_error(cbor_decode(x, ...), class = "zucbor_duplicate_key", info = hex)
    expect_identical(e$status, "ZU_ERR_KEY_COLLISION", info = hex)
    # Accepted on request, keeping both entries.
    v <- cbor_decode(x, duplicate_keys = TRUE, ...)
    expect_length(v, 2)
    e
  }
  e <- conv_error("a2 01 00 c2 41 01 00")               # 1 and bignum 2(h'01')
  expect_identical(e$offset, 3)                          # the second key
  conv_error("a2 c1 00 01 c1 f9 00 00 02", deterministic = TRUE)   # 1(0) and 1(0.0)
  conv_error("a2 c0 74 31 39 37 30 2d 30 31 2d 30 31 54 30 30 3a 30 30 3a 30 30 5a 01 c1 00 02")
  conv_error("a2 d8 64 00 01 d9 03 ec 6a 31 39 37 30 2d 30 31 2d 30 31 02")  # 100(0), 1004
  conv_error("a2 1b 00 00 01 00 00 00 00 00 00 fa 53 80 00 00 00")         # 2^40 int and float
  conv_error("a2 81 01 00 81 18 01 00")                  # [1] and [1] in two bytes
  x <- hex_raw("a2 c2 49 01 00 00 00 00 00 00 00 00 00 fa 5f 80 00 00 00")  # 2^64, bignum and float
  expect_true(cbor_validate(x))
  expect_error(cbor_decode(x, big_integers = "double"), class = "zucbor_duplicate_key")
  e <- expect_error(cbor_decode_seq(hex_raw("00 a2 01 00 c2 41 01 00")),
                    class = "zucbor_duplicate_key")
  expect_identical(e$offset, 4)
})

test_that("keys that stay distinct in R are not refused (#74)", {
  # 0.0 and -0.0 are two keys (design section 6.5), though identical() equates them.
  v <- cbor_decode(hex_raw("a2 f9 00 00 01 f9 80 00 02"))
  expect_identical(1 / unlist(v$keys), c(Inf, -Inf))
  expect_length(cbor_decode(hex_raw("a2 01 00 f9 3c 00 00"))$keys, 2)        # 1L and 1.0
  x <- hex_raw("a2 c2 49 01 00 00 00 00 00 00 00 00 00 fa 5f 80 00 00 00")
  expect_length(cbor_decode(x)$keys, 2)                                       # bigint and double
  expect_length(cbor_decode(hex_raw("a2 01 00 c2 41 01 00"), tags = "keep")$keys, 2)
  # Text keys alone are the walk's to check; a mixed map with distinct keys passes.
  expect_length(cbor_decode(hex_raw("a3 61 61 00 01 00 c2 41 02 00"))$keys, 3)
})

test_that("keys refused once converted, whatever the map becomes (#99, #101, #105)", {
  refused_at <- function(hex, ...) {
    x <- hex_raw(hex)
    expect_true(cbor_validate(x), info = hex)
    e <- expect_error(cbor_decode(x, ...), class = "zucbor_duplicate_key", info = hex)
    expect_identical(e$status, "ZU_ERR_KEY_COLLISION", info = hex)
    e$offset
  }
  # "a" and 55799("a") would be a list with repeated names (#99).
  expect_identical(refused_at("a2 61 61 01 d9 d9 f7 61 61 02"), 4)
  expect_identical(refused_at("81 a2 61 61 01 d9 d9 f7 61 61 02", data_frame = TRUE), 5)
  v <- cbor_decode(hex_raw("a2 61 61 01 d9 d9 f7 61 61 02"), duplicate_keys = TRUE)
  expect_s3_class(v, "cbor_map")
  expect_identical(v$keys, list("a", "a"))
  # null and undefined are both NULL, with or without another key (#101).
  expect_identical(refused_at("a2 f6 01 f7 02"), 3)
  expect_identical(refused_at("a3 f6 01 61 62 02 f7 03"), 6)
  # Every NaN but NA is one key inside a converted key, as in the walk (#105).
  expect_identical(refused_at("a2 81 f9 7e 00 01 81 fb 7f f8 00 00 00 00 00 01 02"), 6)
  expect_identical(refused_at("a2 c1 f9 7e 00 01 c1 fb 7f f8 00 00 00 00 00 01 02"), 6)
  # A typed array keeps NaN payloads, which R cannot tell apart.
  expect_identical(refused_at("a2 d8 56 48 00 00 00 00 00 00 f8 7f 01 d8 56 48 01 00 00 00 00 00 f8 7f 02"), 13)
  # -0 inside a converted key is still not 0.
  expect_length(cbor_decode(hex_raw("a2 81 f9 00 00 01 81 f9 80 00 02"))$keys, 2)
})

test_that("map_keys = \"string\" reports the second key's offset (#104)", {
  e <- expect_error(cbor_decode(hex_raw("82 00 a2 61 31 01 01 02"), map_keys = "string"),
                    class = "zucbor_duplicate_key")
  expect_identical(e$status, "ZU_ERR_KEY_COLLISION")
  expect_identical(e$offset, 6)
})

test_that("converted keys are sorted: the earliest second key of many is found (#107)", {
  offset <- function(hex) {
    e <- expect_error(cbor_decode(hex_raw(hex)), class = "zucbor_duplicate_key", info = hex)
    e$offset
  }
  # Colliding keys that are not neighbours in the input.
  expect_identical(offset("a4 01 00 61 61 00 61 62 00 c2 41 01 00"), 9)
  # Two colliding pairs: the one whose second key comes first is reported.
  expect_identical(offset("a4 c2 41 02 00 01 00 c2 41 01 00 02 00"), 7)
  # A thousand distinct tagged keys and one that repeats the first,
  # so the merge sort takes every pass.
  # Built by hand: the encoder would sort the keys.
  map_of <- function(keys) {
    c(hex_raw("b9 03 e8"), unlist(lapply(keys, function(k) c(cbor_encode(k), as.raw(0)))))
  }
  keys <- c(lapply(0:998, function(i) cbor_tag(1, i)), list(cbor_tag(0, "1970-01-01T00:00:00Z")))
  x <- map_of(keys)
  last <- cbor_encode(keys[[1000]])
  e <- expect_error(cbor_decode(x), class = "zucbor_duplicate_key")
  expect_identical(e$offset, as.numeric(length(x) - length(last) - 1))
  keys[[1000]] <- cbor_tag(0, "2100-01-01T00:00:00Z")
  expect_length(cbor_decode(map_of(keys))$keys, 1000)
})

test_that("checking converted keys takes memory linear in the input (#100)", {
  skip_heavy()
  # Nested maps {1(0): 0, <inner map>: 0} around a 1 MB byte string: every
  # level hashes the map below it, which was a copy of it before.
  x <- c(hex_raw("5a"), writeBin(1e6L, raw(), size = 4, endian = "big"), as.raw(rep(1, 1e6)))
  for (i in 1:100) x <- c(hex_raw("a2 c1 00 00"), x, hex_raw("00"))
  gc(reset = TRUE)
  before <- gc()["Vcells", "used"]
  v <- cbor_decode(x)
  used <- (gc()["Vcells", "max used"] - before) * 8     # a Vcell is 8 bytes
  expect_s3_class(v, "cbor_map")
  expect_lt(used, 10 * length(x))
})
