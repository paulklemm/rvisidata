make_fake_cmd <- function(dir, name, version_exit = 0L, default_exit = 0L, log_file = NULL) {
  if (.Platform$OS.type == "windows") {
    path <- file.path(dir, paste0(name, ".bat"))
    log_line <- if (!is.null(log_file)) {
      sprintf("echo %s %%~1>>\"%s\"", name, normalizePath(log_file, winslash = "\\", mustWork = FALSE))
    }
    lines <- c(
      "@echo off",
      log_line,
      sprintf("if \"%%1\"==\"--version\" exit /b %d", version_exit),
      sprintf("exit /b %d", default_exit)
    )
    writeLines(lines, path)
  } else {
    path <- file.path(dir, name)
    log_line <- if (!is.null(log_file)) {
      sprintf("printf '%%s %%s\\n' '%s' \"$1\" >> '%s'", name, log_file)
    }
    lines <- c(
      "#!/bin/sh",
      log_line,
      sprintf("if [ \"$1\" = \"--version\" ]; then exit %d; fi", version_exit),
      sprintf("exit %d", default_exit)
    )
    writeLines(lines, path)
    Sys.chmod(path, "0755")
  }
  path
}

with_temp_path <- function(dirs, code) {
  old_path <- Sys.getenv("PATH")
  on.exit(Sys.setenv(PATH = old_path), add = TRUE)
  Sys.setenv(PATH = paste(dirs, collapse = .Platform$path.sep))
  force(code)
}

test_that("check_vd succeeds when visidata is available without vd", {
  bin_dir <- tempfile("rvisidata_bin")
  dir.create(bin_dir)
  on.exit(unlink(bin_dir, recursive = TRUE), add = TRUE)

  make_fake_cmd(bin_dir, "visidata", version_exit = 0L)

  with_temp_path(bin_dir, {
    expect_no_warning(expect_no_error(check_vd()))
  })
})

test_that("check_vd succeeds on Windows when vd --version fails but visidata --version succeeds", {
  skip_if_not(.Platform$OS.type == "windows")

  bin_dir <- tempfile("rvisidata_bin")
  dir.create(bin_dir)
  log_file <- tempfile("rvisidata_log")
  on.exit(unlink(c(bin_dir, log_file), recursive = TRUE), add = TRUE)

  make_fake_cmd(bin_dir, "visidata", version_exit = 0L, log_file = log_file)
  make_fake_cmd(bin_dir, "vd", version_exit = 1L, log_file = log_file)

  with_temp_path(bin_dir, {
    expect_no_warning(expect_no_error(check_vd()))
  })

  expect_identical(readLines(log_file), "visidata --version")
})

test_that("check_vd falls back to vd when visidata is absent", {
  bin_dir <- tempfile("rvisidata_bin")
  dir.create(bin_dir)
  on.exit(unlink(bin_dir, recursive = TRUE), add = TRUE)

  make_fake_cmd(bin_dir, "vd", version_exit = 0L)

  with_temp_path(bin_dir, {
    expect_no_warning(expect_no_error(check_vd()))
  })
})

test_that("check_vd errors when neither visidata nor vd succeeds", {
  bin_dir <- tempfile("rvisidata_empty")
  dir.create(bin_dir)
  on.exit(unlink(bin_dir, recursive = TRUE), add = TRUE)

  with_temp_path(bin_dir, {
    expect_error(
      check_vd(),
      "visidata is not installed\\. Please install visidata and try again\\."
    )
  })
})

test_that("get_vd_cmd and vd fall back to visidata when vd is absent", {
  bin_dir <- tempfile("rvisidata_bin")
  dir.create(bin_dir)
  log_file <- tempfile("rvisidata_log")
  on.exit(unlink(c(bin_dir, log_file), recursive = TRUE), add = TRUE)

  make_fake_cmd(bin_dir, "visidata", version_exit = 0L, default_exit = 0L, log_file = log_file)

  old_tmux <- Sys.getenv("TMUX", unset = NA_character_)
  on.exit({
    if (is.na(old_tmux)) {
      Sys.unsetenv("TMUX")
    } else {
      Sys.setenv(TMUX = old_tmux)
    }
  }, add = TRUE)
  Sys.unsetenv("TMUX")

  with_temp_path(bin_dir, {
    expect_identical(get_vd_cmd(), "visidata")
    df <- data.frame(a = 1:2)
    expect_no_warning(expect_identical(vd(df), df))
  })

  calls <- readLines(log_file)
  expect_length(calls, 2L)
  expect_identical(calls[1], "visidata --version")
  expect_match(calls[2], "^visidata .+\\.(csv|json)$")
  expect_true(file.exists(sub("^visidata ", "", calls[2])))
})

test_that("get_vd_cmd prefers vd when vd is available", {
  bin_dir <- tempfile("rvisidata_bin")
  dir.create(bin_dir)
  on.exit(unlink(bin_dir, recursive = TRUE), add = TRUE)

  make_fake_cmd(bin_dir, "vd")
  make_fake_cmd(bin_dir, "visidata")

  old_tmux <- Sys.getenv("TMUX", unset = NA_character_)
  on.exit({
    if (is.na(old_tmux)) {
      Sys.unsetenv("TMUX")
    } else {
      Sys.setenv(TMUX = old_tmux)
    }
  }, add = TRUE)
  Sys.unsetenv("TMUX")

  with_temp_path(bin_dir, {
    expect_identical(get_vd_cmd(), "vd")
  })
})

test_that("get_vd_cmd falls back to visidata when TMUX is set and rvisidata.tmux is FALSE", {
  bin_dir <- tempfile("rvisidata_bin")
  dir.create(bin_dir)
  on.exit(unlink(bin_dir, recursive = TRUE), add = TRUE)

  make_fake_cmd(bin_dir, "visidata")

  old_tmux <- Sys.getenv("TMUX", unset = NA_character_)
  old_opt <- getOption("rvisidata.tmux")
  on.exit({
    if (is.na(old_tmux)) {
      Sys.unsetenv("TMUX")
    } else {
      Sys.setenv(TMUX = old_tmux)
    }
    options(rvisidata.tmux = old_opt)
  }, add = TRUE)
  Sys.setenv(TMUX = "/tmp/tmux-1000/default,1,0")
  options(rvisidata.tmux = FALSE)

  with_temp_path(bin_dir, {
    expect_identical(get_vd_cmd(), "visidata")
  })
})
