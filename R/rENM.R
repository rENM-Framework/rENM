#' Run the end-to-end rENM pipeline for a single bird species
#'
#' Executes the full retrospective ecological niche modeling (rENM)
#' workflow for a single species identified by its four-letter bird
#' banding code. The function wraps the major data acquisition,
#' occurrence processing, variable preparation, time-series modeling,
#' trend analysis, AI reporting, and final report assembly steps
#' implemented across the rENM framework packages.
#'
#' @details
#' This function serves as the top-level orchestration wrapper for the
#' installed rENM framework packages:
#'
#' \itemize{
#'   \item \code{rENM.core}
#'   \item \code{rENM.data}
#'   \item \code{rENM.model}
#'   \item \code{rENM.analysis}
#'   \item \code{rENM.ai}
#'   \item \code{rENM.reports}
#' }
#'
#' For the supplied species alpha code, the function runs the complete
#' pipeline in sequence, including:
#'
#' \enumerate{
#'   \item extraction and preparation of eBird occurrence records,
#'   \item range-based extent determination,
#'   \item clipping of occurrence records to the extent,
#'   \item spatial thinning and record limiting,
#'   \item extraction and staging of MERRA environmental variables,
#'   \item stochastic variable screening,
#'   \item construction of a 5-year-binned rENM time series,
#'   \item climatic suitability trend analyses,
#'   \item centroid, velocity, and hotspot analyses,
#'   \item compilation of report tables, pages, and summary graphics,
#'   \item assembly and submission of an AI-ready suitability package to
#'     the requested provider, or a plain coversheet when \code{ai = NULL},
#'   \item rendering of the resulting narrative or coversheet document, and
#'   \item assembly of the final report.
#' }
#'
#' The function time-stamps the start and end of the run, computes total
#' elapsed time, displays these values on the console, and appends them
#' to the species log file at:
#'
#' \preformatted{
#' <project-dir>/runs/<alpha_code>/_log.txt
#' }
#'
#' The project directory is resolved automatically by each framework
#' package via \code{rENM.core::rENM_project_dir()}, which reads from
#' the \code{rENM.project_dir} option or the \code{RENM_PROJECT_DIR}
#' environment variable.
#'
#' Log entries are written in the framework's standard timestamped format
#' and bracketed with 72-character separator lines for readability. The
#' log ends with a count of the warnings raised during the run, each
#' recorded with the pipeline step that raised it.
#'
#' A provider narrative that fails the checks in
#' \code{rENM.ai::render_ai_docx()} does not stop the run. It is kept as
#' \code{<alpha_code>-Suitability-Trend-Analysis-Rejected.docx} and a
#' coversheet takes its place.
#'
#' The function uses \code{on.exit()} to guarantee that end time and
#' elapsed time are recorded even if the pipeline terminates early, and
#' \code{tryCatch()} to log any error before re-throwing it.
#'
#' @param alpha_code Character scalar. The four-letter bird banding code
#'   for the target species. The value is normalized to uppercase before
#'   processing.
#'
#' @param seed Integer scalar, or \code{NULL}. Random seed for the run.
#'   Default \code{42}.
#'
#'   Several pipeline stages are stochastic: occurrence records are
#'   subsampled by \code{limit_record_count()}, variables are screened by
#'   \code{screen_by_convergence2()}, and \code{create_ensemble_model()}
#'   draws background points and replicate partitions. Fixing the seed
#'   makes a run reproducible, so a published result can be regenerated
#'   exactly. Passing \code{NULL} restores the previous behavior of a
#'   freshly chosen seed on every run.
#'
#'   Note what this does and does not buy. A fixed seed makes the run
#'   repeatable; it does not make any individual figure more reliable,
#'   since it simply selects one realization from the distribution the
#'   pipeline would otherwise sample. State-level statistics computed over
#'   a small number of raster cells remain sensitive to that choice.
#'
#'   Determinism holds within a fixed environment. Two runs with the same
#'   seed, on the same machine and the same R and package versions,
#'   produce identical output apart from embedded timestamps. Changing the
#'   R version, or the versions of the modeling packages underneath
#'   \code{sdm}, can change which draw a given seed produces.
#'
#'   One stage is seeded independently of this argument:
#'   \code{analyze_weighted_centroids()} fixes its own seed internally, so
#'   the centroid regressions are reproducible even when \code{seed} is
#'   \code{NULL}.
#'
#' @param ai Character scalar, one of \code{"claude"}, \code{"chatgpt"}, or
#'   \code{NULL}. Default \code{NULL}, since 1 December 2026; it was
#'   \code{"claude"} from 2 October 2026 and \code{"chatgpt"} before that.
#'   The AI step is experimental, requires an API key, and is billed per
#'   run, so a bare \code{rENM("CODE")} does not call a provider.
#'
#'   Claude is the recommended choice when a narrative is wanted. In
#'   side-by-side tests on the same CASP run both providers passed every
#'   check, and Claude's narrative was better written and more specific.
#'   Measured on identical inputs, a Claude narrative on
#'   \code{claude-opus-5-5} cost $1.11 to $2.42 and took 155 to 218
#'   seconds, varying with how many steps the model takes. ChatGPT on
#'   \code{gpt-5.1} cost $0.09 to $0.11 and took about 56 seconds.
#'
#'   Selects which provider writes the narrative interpretation page:
#'   \code{"chatgpt"} calls \code{rENM.ai::submit_to_chatgpt()},
#'   \code{"claude"} calls \code{rENM.ai::submit_to_claude()}.
#'   \code{NULL} skips the AI call entirely; the report then carries only
#'   the computed scientific results, with a plain coversheet in place of
#'   the narrative page (\code{rENM.ai::assemble_coversheet()}: species
#'   name, included-figures list, framework citation, timestamp). The same
#'   coversheet is substituted whenever \code{"chatgpt"} or \code{"claude"}
#'   is requested but the call fails, so the report always has a title
#'   page even when it carries no generated interpretation.
#'
#' @return Invisibly returns a named list containing:
#' \itemize{
#'   \item \code{alpha_code}: normalized four-letter species code,
#'   \item \code{seed}: the random seed used for the run,
#'   \item \code{ai}: the requested AI provider, or \code{NULL},
#'   \item \code{ai_narrative}: logical, whether a language model produced
#'     the narrative page. \code{FALSE} when \code{ai} was \code{NULL} or
#'     when the call to that provider failed; either way, the run
#'     continues and a coversheet stands in for the narrative page,
#'   \item \code{start_time}: POSIXct start time,
#'   \item \code{end_time}: POSIXct end time,
#'   \item \code{elapsed_time}: difftime object giving total elapsed time,
#'   \item \code{log_file}: full path to the run log file,
#'   \item \code{status}: character string giving the final run status.
#' }
#'
#' The primary purpose of the function is side-effect execution of the
#' complete rENM workflow and generation of its associated outputs.
#'
#' @importFrom utils flush.console
#'
#' @examples
#' \dontrun{
#' rENM("CASP")
#' rENM("CASP", ai = "claude")
#' rENM("CASP", ai = "chatgpt")
#' }
#'
#' @seealso
#' \code{\link[rENM.core:rENM_project_dir]{rENM.core::rENM_project_dir}}
#'
#' @export
rENM <- function(alpha_code, seed = 42, ai = NULL) {

  if (!is.character(alpha_code) || length(alpha_code) != 1L || is.na(alpha_code)) {
    stop("'alpha_code' must be a single non-missing character value.", call. = FALSE)
  }

  alpha_code <- toupper(trimws(alpha_code))

  if (nchar(alpha_code) != 4L) {
    stop("'alpha_code' must be a four-letter bird banding code.", call. = FALSE)
  }

  if (!is.null(seed)) {
    if (!is.numeric(seed) || length(seed) != 1L || !is.finite(seed)) {
      stop("'seed' must be a finite numeric scalar or NULL.", call. = FALSE)
    }
    # Covers limit_record_count(), which draws on the global RNG stream.
    # screen_by_convergence2() and create_timeseries() are passed the seed
    # below, because both run in parallel workers and seed per iteration or
    # per year.
    set.seed(seed)
  }

  if (!is.null(ai)) {
    if (!is.character(ai) || length(ai) != 1L || is.na(ai) ||
        !ai %in% c("chatgpt", "claude")) {
      stop("'ai' must be one of \"chatgpt\", \"claude\", or NULL.", call. = FALSE)
    }
  }

  .required_pkgs <- c(
    "rENM.core",
    "rENM.data",
    "rENM.model",
    "rENM.analysis",
    "rENM.ai",
    "rENM.reports"
  )

  missing_pkgs <- .required_pkgs[
    !vapply(.required_pkgs, requireNamespace, logical(1L), quietly = TRUE)
  ]

  if (length(missing_pkgs) > 0L) {
    stop(
      "The following required packages are not installed: ",
      paste(missing_pkgs, collapse = ", "),
      call. = FALSE
    )
  }

  project_dir <- rENM.core::rENM_project_dir()
  run_dir     <- file.path(project_dir, "runs", alpha_code)
  log_file    <- file.path(run_dir, "_log.txt")

  if (!dir.exists(run_dir)) {
    dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  }

  separator <- paste(rep("-", 72L), collapse = "")

  .timestamp <- function(x) {
    format(x, "%Y-%m-%d %H:%M:%S %Z")
  }

  .log_write <- function(..., append = TRUE) {
    cat(..., file = log_file, sep = "", append = append)
  }

  .log_line <- function(text, time = Sys.time()) {
    stamp <- paste0("[", .timestamp(time), "] ")
    .log_write(stamp, text, "\n")
  }

  start_time   <- Sys.time()
  end_time     <- as.POSIXct(NA_real_, origin = "1970-01-01",
                             tz = attr(start_time, "tzone"))
  elapsed_time <- NA
  status       <- "started"

  on.exit({
    if (is.na(end_time)) {
      end_time <<- Sys.time()
    }
    if (is.na(elapsed_time)[1L]) {
      elapsed_time <<- end_time - start_time
    }

    cat("[", .timestamp(end_time), "] ", "Finished rENM() for ", alpha_code,
        " with status: ", status, ".\n", sep = "")
    cat("Start time:   ", .timestamp(start_time), "\n", sep = "")
    cat("End time:     ", .timestamp(end_time),   "\n", sep = "")
    cat("Elapsed time: ", format(elapsed_time),   "\n", sep = "")
    cat(separator, "\n", sep = "")
    utils::flush.console()

    .log_write("", "\n")
    .log_write(separator, "\n")
    .log_write(separator, "\n")
    .log_line(paste0("Finished rENM() for ", alpha_code,
                     " with status: ", status, "."), time = end_time)
    .log_line(paste0("Run start time: ",     .timestamp(start_time)), time = end_time)
    .log_line(paste0("Run end time: ",       .timestamp(end_time)),   time = end_time)
    .log_line(paste0("Total elapsed time: ", format(elapsed_time)),   time = end_time)
    .log_write(separator, "\n")
  }, add = TRUE)

  cat(separator, "\n", sep = "")
  cat("[", .timestamp(start_time), "] ", "Starting rENM() for ",
      alpha_code, " ...\n", sep = "")
  utils::flush.console()

  .log_write(separator, "\n")
  .log_line(paste0("Starting rENM() for ", alpha_code, " ..."),
            time = start_time)
  .log_line(paste0("Random seed:  ",
                   if (is.null(seed)) "none (run is not reproducible)" else seed),
            time = start_time)
  .log_line(paste0("AI provider:  ",
                   if (is.null(ai)) "none (coversheet only)" else ai),
            time = start_time)
  .log_line(paste0("Run start time: ", .timestamp(start_time)),
            time = start_time)
  .log_write(separator, "\n")

  # Warnings are recorded as they occur and summarized in the run log when the
  # run ends. Without this a batch run under Rscript ended with "There were 22
  # warnings" and no record of what they were or which step raised them.
  # Recording does not muffle: each warning still reaches the console.
  .warnings <- character(0)
  .record_warning <- function(w) {
    calls <- vapply(sys.calls(), function(cl) paste(deparse(cl[[1L]]), collapse = ""),
                    character(1))
    step  <- grep("^rENM\\.(core|data|model|analysis|ai|reports)::", calls, value = TRUE)
    step  <- if (length(step)) sub("^rENM\\.[a-z]+::", "", step[[1L]]) else "rENM"
    # Packages that format messages with cli add terminal colour codes when
    # the session supports colour, as RStudio does; they are noise in a log.
    msg   <- gsub("\033\\[[0-9;]*m", "", conditionMessage(w))
    msg   <- gsub("[[:space:]]+", " ", trimws(msg))
    if (nchar(msg) > 200L) msg <- paste0(substr(msg, 1L, 197L), "...")
    .warnings <<- c(.warnings, paste0(step, "(): ", msg))
  }

  on.exit({
    if (length(.warnings)) {
      tab <- sort(table(.warnings), decreasing = TRUE)
      .log_write(separator, "\n")
      .log_line(sprintf("Warnings during this run: %d (%d distinct)",
                        length(.warnings), length(tab)))
      for (k in seq_along(tab)) {
        .log_write(sprintf("  %3d x %s\n", tab[[k]], names(tab)[[k]]))
      }
    } else {
      .log_line("Warnings during this run: none")
    }
  }, add = TRUE, after = FALSE)

  withCallingHandlers(tryCatch({

    # ==========================================================================
    # rENM processing pipeline
    # ==========================================================================

    # --------------------------------------------------------------------------
    # --- DATA ASSEMBLY --------------------------------------------------------

    rENM.data::get_ebird_occurrences(alpha_code)
    rENM.data::remove_duplicate_occurrences(alpha_code)
    # The extent comes from the GAP range polygon, not the records, so it can
    # be set first. Clipping to it before thinning and capping keeps records
    # the models could never use from taking places under the record cap.
    rENM.data::find_range_extent(alpha_code)
    rENM.data::clip_occurrences(alpha_code)
    rENM.data::thin_occurrences2(alpha_code)
    rENM.data::limit_record_count(alpha_code)
    rENM.data::tidy_occurrences(alpha_code)
    rENM.data::get_merra_variables(alpha_code)

    # --------------------------------------------------------------------------
    # --- TIME SERIES CONSTRUCTION --------------------------------------------

    rENM.model::stage_occurrences(alpha_code)
    rENM.model::screen_by_convergence2(alpha_code, seed = seed)
    rENM.model::stage_screened_variables(alpha_code)
    rENM.model::create_timeseries(alpha_code, seed = seed)

    # --------------------------------------------------------------------------
    # --- TIME SERIES ANALYSIS -------------------------------------------------

    rENM.analysis::find_suitability_trend(alpha_code)
    rENM.analysis::find_trend_percentages(alpha_code)
    rENM.analysis::find_range_change_percentages(alpha_code)
    rENM.analysis::create_state_trend_analysis(alpha_code)
    rENM.analysis::analyze_weighted_centroids(alpha_code)
    rENM.analysis::find_bioclimatic_velocity(alpha_code)
    rENM.analysis::save_trend_plot_with_centroids(alpha_code)
    rENM.analysis::gather_variable_contributions(alpha_code)
    rENM.analysis::summarize_variable_contributions(alpha_code)
    rENM.analysis::create_suitability_change_map(alpha_code)
    # Runs here rather than beside the first call, because the change-trend
    # raster it summarizes is produced by the line above. The narrative
    # reports positive and negative change-trend areas alongside the
    # suitability-trend ones, and without this the only source for those
    # figures was the model's own arithmetic on the raster.
    rENM.analysis::find_trend_percentages(
      alpha_code, layer = "Suitability-Change-Trend"
    )
    rENM.analysis::create_hot_spot_map(alpha_code)
    rENM.analysis::find_boundary_trend_statistics(alpha_code)

    # --------------------------------------------------------------------------
    # --- SUMMARIZE OUTPUTS ----------------------------------------------------

    rENM.reports::gather_suitability_maps(alpha_code)
    rENM.reports::gather_range_maps(alpha_code)
    rENM.reports::gather_suitability_trend_stats(alpha_code)
    rENM.reports::create_suitability_trend_summary_table(alpha_code)
    rENM.reports::create_variable_trend_summary_table(alpha_code)
    rENM.reports::gather_top_variable_trend_maps(alpha_code)
    rENM.reports::create_centroid_trend_summary_table(alpha_code)

    # --------------------------------------------------------------------------
    # --- GenAI ANALYSIS -------------------------------------------------------

    # The narrative depends on an external service that can fail for reasons
    # having nothing to do with the data: a timeout, a rate limit, an outage.
    # Everything of scientific value is computed and written by this point,
    # so a failure here costs the narrative section rather than the run.
    # assemble_final_report() treats that page as optional, so the report
    # still assembles without it. ai = NULL skips the call outright.
    ai_narrative <- FALSE

    if (!is.null(ai)) {
      ai_narrative <- tryCatch({
        rENM.ai::assemble_ai_package(alpha_code)
        switch(
          ai,
          chatgpt = rENM.ai::submit_to_chatgpt(alpha_code),
          claude  = rENM.ai::submit_to_claude(alpha_code)
        )
        rENM.ai::render_ai_docx(alpha_code)
        TRUE
      }, error = function(e) {
        msg <- conditionMessage(e)
        message("[", .timestamp(Sys.time()), "] GenAI narrative failed for ",
                alpha_code, "; continuing without it: ", msg)
        utils::flush.console()
        .log_line(paste0("GenAI narrative FAILED (run continues): ", msg))
        # The coversheet below would otherwise overwrite the provider document.
        kept <- .keep_rejected_narrative(run_dir, alpha_code)
        if (!is.na(kept)) {
          message("[", .timestamp(Sys.time()), "] Provider narrative kept as ", kept)
          .log_line(paste0("Provider narrative kept as ", kept))
        }
        FALSE
      })
    }

    # No language-model narrative, whether by request (ai = NULL) or because
    # the call above failed: build the plain coversheet instead, so the
    # report still has a title page for that slot.
    if (!ai_narrative) {
      tryCatch({
        rENM.ai::assemble_coversheet(alpha_code)
        rENM.ai::render_ai_docx(alpha_code, narrative = FALSE)
      }, error = function(e) {
        msg <- conditionMessage(e)
        message("[", .timestamp(Sys.time()), "] Coversheet generation failed for ",
                alpha_code, "; continuing without a narrative page: ", msg)
        utils::flush.console()
        .log_line(paste0("Coversheet generation FAILED (run continues): ", msg))
      })
    }

    # --------------------------------------------------------------------------
    # --- REPORT GENERATION ----------------------------------------------------

    rENM.reports::assemble_suitability_timeseries_page(alpha_code)
    rENM.reports::assemble_range_timeseries_page(alpha_code)
    rENM.reports::assemble_suitability_trends_page(alpha_code)
    rENM.reports::assemble_state_trends_page(alpha_code)
    rENM.reports::assemble_centroid_trends_page(alpha_code)
    rENM.reports::assemble_variable_trends_page(alpha_code)
    rENM.reports::assemble_variable_trend_maps_page(alpha_code)
    rENM.reports::assemble_final_report(alpha_code)

    # ==========================================================================

    end_time     <- Sys.time()
    elapsed_time <- end_time - start_time
    status       <- "success"

    invisible(list(
      alpha_code   = alpha_code,
      seed         = seed,
      ai           = ai,
      ai_narrative = ai_narrative,
      start_time   = start_time,
      end_time     = end_time,
      elapsed_time = elapsed_time,
      log_file     = log_file,
      status       = status
    ))

  }, error = function(e) {

    end_time     <- Sys.time()
    elapsed_time <- end_time - start_time
    status       <- "error"

    msg <- conditionMessage(e)

    cat("[", .timestamp(end_time), "] ERROR in rENM() for ",
        alpha_code, ": ", msg, "\n", sep = "")
    utils::flush.console()

    .log_write(separator, "\n")
    .log_line(paste0("ERROR in rENM() for ", alpha_code, ": ", msg),
              time = end_time)
    .log_line(paste0("Run start time: ",              .timestamp(start_time)), time = end_time)
    .log_line(paste0("Run end time: ",                .timestamp(end_time)),   time = end_time)
    .log_line(paste0("Elapsed time before failure: ", format(elapsed_time)),   time = end_time)
    .log_write(separator, "\n")

    stop(e)
  }), warning = .record_warning)
}

#' Keep a provider narrative that failed, before the coversheet replaces it
#'
#' @details
#' When the GenAI step fails, \code{rENM()} writes the coversheet under the
#' same file name as the provider's document, which destroyed the only local
#' copy of the narrative. A Claude narrative was lost this way after failing
#' the fixed-text check on nothing more than curly quotes in the citation.
#' The document is renamed rather than copied so the coversheet can never be
#' mistaken for it, and report assembly reads only the PDF, so the kept file
#' cannot reach a report.
#'
#' @param run_dir Character. The run directory, \code{runs/<alpha_code>}.
#' @param alpha_code Character. Upper-case alpha code.
#'
#' @return The path of the kept file, or \code{NA} if there was nothing to
#'   keep or the rename failed.
#'
#' @keywords internal
#' @noRd
.keep_rejected_narrative <- function(run_dir, alpha_code) {
  docx <- file.path(run_dir, "Summaries", "pages",
                    sprintf("%s-Suitability-Trend-Analysis.docx", alpha_code))
  if (!file.exists(docx)) return(NA_character_)
  kept <- sub("\\.docx$", "-Rejected.docx", docx)
  if (file.rename(docx, kept)) kept else NA_character_
}
