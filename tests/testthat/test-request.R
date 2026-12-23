
# ============================================================
# test-request.R
#
# HTTP request and credential-specific authentication tests.
#
# All tests are offline and use fake credentials.
# ============================================================


# ------------------------------------------------------------
# Helper: isolate token cache for each request test
# ------------------------------------------------------------

local_request_auth_cache <- function(env = parent.frame()) {

  old_tokens <- .tuiksdmx_auth$tokens

  .tuiksdmx_auth$tokens <- new.env(
    parent = emptyenv()
  )

  withr::defer(
    .tuiksdmx_auth$tokens <- old_tokens,
    envir = env
  )

  invisible(NULL)
}


# ------------------------------------------------------------
# Helper: store a fake token for a fake API key
# ------------------------------------------------------------

set_request_test_token <- function(api_key, token) {

  cache_id <- tuik_token_cache_id(api_key)

  assign(
    cache_id,
    token,
    envir = .tuiksdmx_auth$tokens
  )

  invisible(NULL)
}


# ------------------------------------------------------------
# Explicit API key propagation
# ------------------------------------------------------------

test_that("tuik_perform forwards the explicit API key", {

  local_request_auth_cache()

  withr::local_envvar(
    TUIK_SDMX_API_KEY = "ENV_TEST_KEY"
  )

  received_key <- NULL

  testthat::local_mocked_bindings(
    tuik_build_request = function(
    path, query, accept, api_key = NULL
    ) {
      received_key <<- api_key
      httr2::request("https://example.com/test")
    }
  )

  httr2::local_mocked_responses(
    function(req) {
      httr2::response(status_code = 200)
    }
  )

  resp <- tuik_perform(
    path = "test",
    max_tries = 1,
    api_key = "EXPLICIT_TEST_KEY"
  )

  expect_identical(
    received_key,
    "EXPLICIT_TEST_KEY"
  )

  expect_equal(
    httr2::resp_status(resp),
    200L
  )
})


# ------------------------------------------------------------
# HTTP 401 followed by successful refresh
# ------------------------------------------------------------

test_that("HTTP 401 refreshes only the selected API key", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_A",
    "OLD_TOKEN_A"
  )

  set_request_test_token(
    "TEST_KEY_B",
    "TOKEN_B"
  )

  request_count <- 0L
  refresh_count <- 0L
  used_tokens <- character()

  testthat::local_mocked_bindings(
    tuik_build_request = function(
    path, query, accept, api_key = NULL
    ) {

      expect_identical(api_key, "TEST_KEY_A")

      used_tokens <<- c(
        used_tokens,
        tuik_cached_token(api_key = api_key)
      )

      httr2::request("https://example.com/test")
    },

    tuik_get_access_token = function(api_key = NULL) {

      refresh_count <<- refresh_count + 1L

      expect_identical(api_key, "TEST_KEY_A")

      "NEW_TOKEN_A"
    }
  )

  httr2::local_mocked_responses(
    function(req) {

      request_count <<- request_count + 1L

      httr2::response(
        status_code = if (request_count == 1L) 401 else 200,
        headers = list(
          "content-type" = "application/json"
        ),
        body = charToRaw("{}")
      )
    }
  )

  expect_message(
    resp <- tuik_perform(
      path = "test",
      max_tries = 1,
      api_key = "TEST_KEY_A"
    ),
    "HTTP 401 received. Refreshing access token and retrying...",
    fixed = TRUE
  )

  expect_equal(request_count, 2L)
  expect_equal(refresh_count, 1L)

  expect_identical(
    used_tokens,
    c("OLD_TOKEN_A", "NEW_TOKEN_A")
  )

  expect_equal(
    httr2::resp_status(resp),
    200L
  )

  expect_identical(
    tuik_cached_token(api_key = "TEST_KEY_B"),
    "TOKEN_B"
  )
})


# ------------------------------------------------------------
# Two consecutive HTTP 401 responses
# ------------------------------------------------------------

test_that("second HTTP 401 stops and clears only rejected token", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_A",
    "OLD_TOKEN_A"
  )

  set_request_test_token(
    "TEST_KEY_B",
    "TOKEN_B"
  )

  request_count <- 0L
  refresh_count <- 0L

  testthat::local_mocked_bindings(
    tuik_build_request = function(
    path, query, accept, api_key = NULL
    ) {
      expect_identical(api_key, "TEST_KEY_A")
      httr2::request("https://example.com/test")
    },

    tuik_get_access_token = function(api_key = NULL) {

      refresh_count <<- refresh_count + 1L

      expect_identical(api_key, "TEST_KEY_A")

      "NEW_TOKEN_A"
    }
  )

  httr2::local_mocked_responses(
    function(req) {

      request_count <<- request_count + 1L

      httr2::response(
        status_code = 401,
        headers = list(
          "content-type" = "application/json"
        ),
        body = charToRaw('{"error":"Unauthorized"}')
      )
    }
  )

  expect_error(
    suppressMessages(
      tuik_perform(
        path = "test",
        max_tries = 1,
        api_key = "TEST_KEY_A"
      )
    ),
    "HTTP status: 401",
    fixed = TRUE
  )

  expect_equal(request_count, 2L)
  expect_equal(refresh_count, 1L)

  id_a <- tuik_token_cache_id("TEST_KEY_A")

  expect_false(
    exists(
      id_a,
      envir = .tuiksdmx_auth$tokens,
      inherits = FALSE
    )
  )

  expect_identical(
    tuik_cached_token(api_key = "TEST_KEY_B"),
    "TOKEN_B"
  )
})


# ------------------------------------------------------------
# Authentication refresh failure
# ------------------------------------------------------------

test_that("failed HTTP 401 refresh leaves rejected token cleared", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_A",
    "OLD_TOKEN_A"
  )

  set_request_test_token(
    "TEST_KEY_B",
    "TOKEN_B"
  )

  testthat::local_mocked_bindings(
    tuik_build_request = function(
    path, query, accept, api_key = NULL
    ) {
      httr2::request("https://example.com/test")
    },

    tuik_get_access_token = function(api_key = NULL) {

      expect_identical(api_key, "TEST_KEY_A")

      stop(
        "MOCK_REFRESH_FAILURE",
        call. = FALSE
      )
    }
  )

  httr2::local_mocked_responses(
    function(req) {
      httr2::response(status_code = 401)
    }
  )

  expect_error(
    suppressMessages(
      tuik_perform(
        path = "test",
        max_tries = 1,
        api_key = "TEST_KEY_A"
      )
    ),
    "MOCK_REFRESH_FAILURE",
    fixed = TRUE
  )

  id_a <- tuik_token_cache_id("TEST_KEY_A")

  expect_false(
    exists(
      id_a,
      envir = .tuiksdmx_auth$tokens,
      inherits = FALSE
    )
  )

  expect_identical(
    tuik_cached_token(api_key = "TEST_KEY_B"),
    "TOKEN_B"
  )
})


# ------------------------------------------------------------
# HTTP 403: no token refresh
# ------------------------------------------------------------

test_that("HTTP 403 does not trigger token refresh", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_A",
    "TOKEN_A"
  )

  request_count <- 0L

  testthat::local_mocked_bindings(
    tuik_build_request = function(
    path, query, accept, api_key = NULL
    ) {
      httr2::request("https://example.com/test")
    },

    tuik_refresh_token = function(api_key = NULL) {
      stop("Refresh must not be called.")
    }
  )

  httr2::local_mocked_responses(
    function(req) {

      request_count <<- request_count + 1L

      httr2::response(
        status_code = 403,
        headers = list(
          "content-type" = "application/json"
        ),
        body = charToRaw('{"error":"Forbidden"}')
      )
    }
  )

  expect_error(
    tuik_perform(
      path = "test",
      max_tries = 1,
      api_key = "TEST_KEY_A"
    ),
    "HTTP status: 403",
    fixed = TRUE
  )

  expect_equal(request_count, 1L)

  expect_identical(
    tuik_cached_token(api_key = "TEST_KEY_A"),
    "TOKEN_A"
  )
})


# ------------------------------------------------------------
# HTTP error body confidentiality
# ------------------------------------------------------------

test_that("HTTP errors do not expose server response body", {

  local_request_auth_cache()

  testthat::local_mocked_bindings(
    tuik_build_request = function(
    path, query, accept, api_key = NULL
    ) {
      httr2::request("https://example.com/test")
    }
  )

  httr2::local_mocked_responses(
    function(req) {
      httr2::response(
        status_code = 500,
        headers = list(
          "content-type" = "application/json"
        ),
        body = charToRaw(
          '{"error":"Failed with token FAKE_SECRET_TOKEN"}'
        )
      )
    }
  )

  error_message <- tryCatch(
    {
      tuik_perform(
        path = "test",
        max_tries = 1,
        api_key = "TEST_KEY_A"
      )

      NA_character_
    },
    error = function(e) conditionMessage(e)
  )

  expect_match(
    error_message,
    "HTTP status: 500",
    fixed = TRUE
  )

  expect_false(
    grepl(
      "FAKE_SECRET_TOKEN",
      error_message,
      fixed = TRUE
    )
  )

  expect_match(
    error_message,
    "Server response body omitted for security.",
    fixed = TRUE
  )
})


# ------------------------------------------------------------
# Diagnostic probe: HTTP 401 handling
# ------------------------------------------------------------

test_that("tuik_probe refreshes the selected token after HTTP 401", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_A",
    "OLD_TOKEN_A"
  )

  set_request_test_token(
    "TEST_KEY_B",
    "TOKEN_B"
  )

  request_count <- 0L
  refresh_count <- 0L

  testthat::local_mocked_bindings(
    tuik_build_request = function(
    path, query, accept, api_key = NULL
    ) {
      expect_identical(api_key, "TEST_KEY_A")
      httr2::request("https://example.com/test")
    },

    tuik_get_access_token = function(api_key = NULL) {

      refresh_count <<- refresh_count + 1L

      expect_identical(api_key, "TEST_KEY_A")

      "NEW_TOKEN_A"
    }
  )

  httr2::local_mocked_responses(
    function(req) {

      request_count <<- request_count + 1L

      httr2::response(
        status_code = if (request_count == 1L) 401 else 200
      )
    }
  )

  resp <- tuik_probe(
    path = "test",
    api_key = "TEST_KEY_A"
  )

  expect_equal(request_count, 2L)
  expect_equal(refresh_count, 1L)

  expect_equal(
    httr2::resp_status(resp),
    200L
  )

  expect_identical(
    tuik_cached_token(api_key = "TEST_KEY_B"),
    "TOKEN_B"
  )
})


# ------------------------------------------------------------
# Request construction and retry configuration
# ------------------------------------------------------------

test_that("tuik_build_request builds URL, query, headers, and timeout", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_REQ",
    "FAKE_BEARER_TOKEN"
  )

  req <- tuik_build_request(
    path = "dataflow/TR/all/latest",
    query = list(startPeriod = "2026-01", endPeriod = "2026-03"),
    accept = "application/vnd.sdmx.data+csv;version=2.0",
    api_key = "TEST_KEY_REQ"
  )

  expect_s3_class(req, "httr2_request")
  expect_identical(
    req$url,
    paste0(
      "https://nsiws.tuik.gov.tr/rest/dataflow/TR/all/latest",
      "?startPeriod=2026-01&endPeriod=2026-03"
    )
  )
  expect_true("Authorization" %in% names(req$headers))
  expect_identical(
    req$headers$Accept,
    "application/vnd.sdmx.data+csv;version=2.0"
  )
  expect_identical(req$options$timeout_ms, 30000)
})


test_that("tuik_perform configures retry_on_failure and max_tries by default", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_RETRY",
    "FAKE_BEARER_TOKEN"
  )

  captured_req <- NULL

  httr2::local_mocked_responses(
    function(req) {
      captured_req <<- req
      httr2::response(status_code = 200)
    }
  )

  resp <- tuik_perform(
    path = "dataflow/TR/all/latest",
    timeout = 45,
    api_key = "TEST_KEY_RETRY"
  )

  expect_equal(httr2::resp_status(resp), 200L)
  expect_s3_class(captured_req, "httr2_request")
  expect_identical(
    captured_req$url,
    "https://nsiws.tuik.gov.tr/rest/dataflow/TR/all/latest"
  )
  expect_true("Authorization" %in% names(captured_req$headers))
  expect_identical(captured_req$options$timeout_ms, 45000)
  expect_equal(captured_req$policies$retry_max_tries, 3)
  expect_true(isTRUE(captured_req$policies$retry_on_failure))
})


test_that("tuik_perform with max_tries = 1 disables retries cleanly", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_NO_RETRY",
    "FAKE_BEARER_TOKEN"
  )

  attempts <- 0L

  httr2::local_mocked_responses(
    function(req) {
      attempts <<- attempts + 1L
      httr2::response(status_code = 503)
    }
  )

  expect_error(
    tuik_perform(
      path = "test",
      max_tries = 1,
      api_key = "TEST_KEY_NO_RETRY"
    ),
    "HTTP status: 503",
    fixed = TRUE
  )

  expect_identical(attempts, 1L)

  expect_error(
    tuik_perform(
      path = "test",
      max_tries = 0,
      api_key = "TEST_KEY_NO_RETRY"
    ),
    "positive whole number",
    fixed = TRUE
  )

  expect_error(
    tuik_perform(
      path = "test",
      max_tries = 1.5,
      api_key = "TEST_KEY_NO_RETRY"
    ),
    "positive whole number",
    fixed = TRUE
  )

  expect_error(
    tuik_perform(
      path = "test",
      max_tries = Inf,
      api_key = "TEST_KEY_NO_RETRY"
    ),
    "positive whole number",
    fixed = TRUE
  )
})


test_that("tuik_probe configures retry_on_failure and max_tries", {

  local_request_auth_cache()

  set_request_test_token(
    "TEST_KEY_PROBE",
    "FAKE_BEARER_TOKEN"
  )

  captured_req <- NULL

  httr2::local_mocked_responses(
    function(req) {
      captured_req <<- req
      httr2::response(status_code = 404)
    }
  )

  resp <- tuik_probe(
    path = "data/DF_TEST/all",
    timeout = 50,
    api_key = "TEST_KEY_PROBE"
  )

  expect_equal(httr2::resp_status(resp), 404L)
  expect_s3_class(captured_req, "httr2_request")
  expect_identical(captured_req$options$timeout_ms, 50000)
  expect_equal(captured_req$policies$retry_max_tries, 3)
  expect_true(isTRUE(captured_req$policies$retry_on_failure))
})
