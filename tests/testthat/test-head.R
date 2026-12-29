# The head table against an independent one, spec_formats() in
# helper-local.R, written from the MessagePack specification's format list
# (msgpack/spec.md, "Overview").

test_that("every one of the 256 head bytes matches the specification", {
  got <- as.data.frame(.Call(zmp_head_table))
  want <- spec_formats()
  bad <- which(rowSums(got != want) > 0)
  expect(length(bad) == 0L, sprintf("bytes differ from the spec: %s",
    paste(sprintf("0x%02x", bad - 1L), collapse = ", ")))
})

test_that("a lone byte is a whole object exactly where the spec says", {
  # Complete on its own: every fixint, nil, the booleans, and the empty
  # fixmap, fixarray and fixstr. Every other byte promises more bytes, and
  # 0xc1 is never used at all.
  whole <- c(0x00:0x7f, 0x80, 0x90, 0xa0, 0xc0, 0xc2, 0xc3, 0xe0:0xff)
  got <- vapply(0:255, function(b) mp_fault_class(as.raw(b)), character(1))
  expect_identical(which(got == "ok") - 1L, as.integer(whole))
  expect_true(all(got[-(whole + 1L)] == "zumsgpack_parse_error"))
  expect_identical(fault_of(as.raw(0xc1))$status, "ZMP_ERR_RESERVED")
})
