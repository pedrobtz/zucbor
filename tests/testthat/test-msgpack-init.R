test_that("the compiled library is loaded", {
  expect_true("zumsgpack" %in% names(getLoadedDLLs()))
})

test_that("native symbols resolve only through the registration table", {
  # R_useDynamicSymbols(dll, FALSE) in src/init.c: an entry point missing
  # from the .Call table must not be reachable by name.
  dll <- getLoadedDLLs()[["zumsgpack"]]
  expect_false(dll[["dynamicLookup"]])
})

test_that("no test file has anything but tests at its top level (#47, #79)", {
  # shuffle = TRUE reorders a file's top-level expressions, so a helper
  # defined there can be called before it exists (#47); helpers live in
  # helper-*.R. gates.yaml runs the suite shuffled, with its seed printed.
  files <- list.files(test_path(), pattern = "^test-.*[.]R$", full.names = TRUE)
  expect_gt(length(files), 15L)
  for (f in files) {
    heads <- vapply(as.list(parse(f, keep.source = FALSE)),
                    function(e) if (is.call(e)) deparse(e[[1]]) else "<not a call>", "")
    expect_identical(setdiff(heads, "test_that"), character(), info = basename(f))
  }
})
