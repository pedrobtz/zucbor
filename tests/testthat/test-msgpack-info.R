test_that("both providers' functions link and work", {
  expect_true(zumsgpack_info()$providers_ok)
})

test_that("the provider versions are reported as strings (#86)", {
  info <- zumsgpack_info()
  expect_match(info$zufast_version, "^[0-9]+\\.[0-9]+\\.[0-9]+$")
  expect_match(info$zubin_version, "^[0-9]+\\.[0-9]+\\.[0-9]+$")
  # At least the LinkingTo: minimums, and the versions compiled against are
  # the ones installed, which a check always builds with.
  expect_gte(numeric_version(info$zufast_version), "0.1.0")
  expect_gte(numeric_version(info$zubin_version), "0.1.0")
  expect_identical(info$zufast_version, as.character(utils::packageVersion("zufast")))
  expect_identical(info$zubin_version, as.character(utils::packageVersion("zubin")))
})

test_that("the depth ceiling is zucbor's", {
  expect_identical(zumsgpack_info()$max_depth_cap, 1023L)
})

test_that("default limits are the design's", {
  lim <- zumsgpack_info()$limits
  expect_identical(lim$max_depth, 256L)
  expect_identical(lim$max_size, 64 * 1024^2)
  expect_identical(lim$max_items, 1e6)
  expect_identical(lim$max_cells, 1e7)
  expect_lte(lim$max_depth, zumsgpack_info()$max_depth_cap)
})

test_that("zumsgpack_info() prints its fields (#86)", {
  info <- zumsgpack_info()
  out <- utils::capture.output(res <- withVisible(print(info)))
  expect_identical(out, c(
    "<zumsgpack_info>",
    paste("zufast:   ", info$zufast_version),
    paste("zubin:    ", info$zubin_version),
    "max_depth: 256 (at most 1023)",
    "max_size:  67108864 bytes",
    "max_items: 1000000",
    "max_cells: 10000000",
    "self-test: ok"
  ))
  expect_false(res$visible)
  expect_identical(res$value, info)
})
