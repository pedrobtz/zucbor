test_that("zmp_limit_is_small() tells small limits from large ones", {
  expect_true(zmp_limit_is_small(10))
  expect_false(zmp_limit_is_small(5000))
  expect_true(zmp_limit_is_small(1000))
  expect_false(zmp_limit_is_small(1001))
  expect_error(zmp_limit_is_small("a"))
})
