# tuiksdmx (development version)

* Declare minimum versions for imported and suggested packages in `DESCRIPTION`, including `httr2 (>= 1.0.4)`, `xml2 (>= 1.0.0)`, `dplyr (>= 1.0.0)`, `purrr (>= 0.2.3)`, `tibble (>= 2.0.0)`, `readr (>= 2.0.0)`, `rlang (>= 0.3.0)`, `digest (>= 0.4.0)`, and `withr (>= 2.3.0)`.
* Guard `tuik_perform(..., max_tries = 1)` against calling `httr2::req_retry()` so `tuiksdmx` works across `httr2` 1.0.4 through 1.0.7 as well as 1.1.0 and newer.
* Add offline regression tests for request construction and retry configuration (`retry_on_failure = TRUE`).
* Add `oldrel-1` and `httr2` 1.0.4 CI checks and document the Windows `install.packages("httr2", type = "binary")` workaround for older R versions.

# tuiksdmx 0.1.1

* Sanitize authentication HTTP and JSON parsing errors so credentials and sensitive response contents are not exposed in error conditions.
* Require testthat >= 3.1.7 for the mocked test suite.
* Make SDMX help examples self-contained while retaining authenticated-example safeguards.
* Exclude local credentials, private keys, logs, caches and development archives from source builds.
* Add Linux R-devel CRAN validation, including indexed PDF manual checks.

# tuiksdmx 0.1.0

## Initial release

* Add authenticated access to the TÜİK SDMX REST service, including token management.
* Support Dataflow discovery and DSD, concept, and codelist exploration.
* Build and validate metadata-driven SDMX queries, and retrieve observations.
* Support observation-period selection and optional label decoding.
* Explore observed dimension values separately from theoretical codelist domains.
* Document safeguards for broad downloads and performance considerations.
* Add six introductory and advanced workflow vignettes and offline tests.
* Verify small authenticated live API requests for labour force and CPI Dataflows.
* Add the package hex sticker logo and publication-ready documentation.

The 0.1.0 series is distributed from GitHub. See GitHub Releases for published tags; no CRAN publication is claimed.
