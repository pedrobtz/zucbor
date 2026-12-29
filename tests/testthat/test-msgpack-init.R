test_that("the compiled library is loaded, and the R code calls into it (#86)", {
  # MessagePack's entry points are the zmp_ ones in zucbor's table.
  expect_true("zucbor" %in% names(getLoadedDLLs()))
  routines <- grep("^zmp_", names(getDLLRegisteredRoutines("zucbor")$.Call), value = TRUE)
  expect_setequal(routines, c("zmp_build_info", "zmp_status_names", "zmp_head_table",
                              "zmp_check_raw", "zmp_decode_raw", "zmp_encode_raw",
                              "zmp_annotate_raw", "zmp_key_compare_count"))
  for (r in routines) {
    sym <- get(r, envir = asNamespace("zucbor"))
    expect_s3_class(sym, "NativeSymbolInfo")
    expect_identical(sym$dll[["name"]], "zucbor", info = r)
  }
})

test_that("native symbols resolve only through the registration table", {
  # R_useDynamicSymbols(dll, FALSE) in src/init.c: an entry point missing
  # from the .Call table must not be reachable by name.
  dll <- getLoadedDLLs()[["zucbor"]]
  expect_false(dll[["dynamicLookup"]])
})

test_that("no test file has anything but tests at its top level (#47, #79)", {
  # shuffle = TRUE reorders a file's top-level expressions, so a helper
  # defined there can be called before it exists (#47); helpers live in
  # helper-*.R. hardening.yaml runs the suite shuffled, with its seed printed.
  files <- list.files(test_path(), pattern = "^test-.*[.]R$", full.names = TRUE)
  expect_gt(length(files), 15L)
  for (f in files) {
    heads <- vapply(as.list(parse(f, keep.source = FALSE)),
                    function(e) if (is.call(e)) deparse(e[[1]]) else "<not a call>", "")
    expect_identical(setdiff(heads, "test_that"), character(), info = basename(f))
  }
})
