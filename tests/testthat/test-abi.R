# zu-family R3 (#52): src/Makevars compiles with $(C_VISIBILITY), so
# zucbor.so exports R_init_zucbor and nothing else. Every other entry point
# is reached through the registration table (test-init.R).

test_that("the shared object exports exactly R_init_zucbor", {
  skip_on_cran()
  skip_on_os("windows")
  # covr links the gcov runtime into the shared object, which exports its own
  # symbols.
  skip_if(nzchar(Sys.getenv("R_COVR")), "coverage build")
  skip_if(!nzchar(Sys.which("nm")), "nm not available")
  path <- getLoadedDLLs()[["zucbor"]][["path"]]
  syms <- exported_symbols(path)
  skip_if(is.null(syms))
  # A coverage build links an instrumentation runtime (libgcov, LLVM's
  # profile runtime) that exports symbols of its own; that is not the shared
  # object CRAN builds, and every R-CMD-check leg runs this test on one that
  # is.
  skip_if(any(grepl("gcov|llvm_prf|llvm_profile", syms)), "instrumented build")
  expect_identical(syms, "R_init_zucbor")
})
