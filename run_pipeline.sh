#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

PYDL="download_datasets.py"
SRC="lyndon_benchmark.cpp"
BIN="lyndon_benchmark"
DATA_DIR="${ROOT_DIR}/datasets"
RESULTS_ROOT="${ROOT_DIR}/results"
TS="$(date +%Y%m%d_%H%M%S)"
RESULTS_DIR="${RESULTS_ROOT}/${TS}"

VERIFY_N="${VERIFY_N:-5000}"
VERIFY_ITERS="${VERIFY_ITERS:-25}"
BENCH_RUNS="${BENCH_RUNS:-5}"
PROFILE_RUNS="${PROFILE_RUNS:-1}"
MAXLEN="${MAXLEN:-5000000}"
DO_PROFILE="${DO_PROFILE:-1}"

mkdir -p "$DATA_DIR" "$RESULTS_DIR"

log() {
  printf '%s\n' "$*"
}

REAL_FILES=()
for f in english.txt dna.txt bible.txt e.coli world192.txt; do
  if [[ -f "${DATA_DIR}/${f}" ]]; then
    REAL_FILES+=("${DATA_DIR}/${f}")
  fi
done

log "[config] ROOT_DIR=${ROOT_DIR}"
log "[config] RESULTS_DIR=${RESULTS_DIR}"
log "[config] VERIFY_N=${VERIFY_N} VERIFY_ITERS=${VERIFY_ITERS}"
log "[config] BENCH_RUNS=${BENCH_RUNS} PROFILE_RUNS=${PROFILE_RUNS}"
log "[config] MAXLEN=${MAXLEN} DO_PROFILE=${DO_PROFILE}"

log "[1/6] Download datasets"
python3 "${PYDL}" --outdir "${DATA_DIR}" 2>"${RESULTS_DIR}/download_stderr.txt" | tee "${RESULTS_DIR}/download_stdout.txt"

REAL_FILES=()
for f in english.txt dna.txt bible.txt e.coli world192.txt; do
  if [[ -f "${DATA_DIR}/${f}" ]]; then
    REAL_FILES+=("${DATA_DIR}/${f}")
  fi
done

log "[2/6] Compile benchmark"
g++ -std=c++17 -O2 "${SRC}" -o "${BIN}" 2>"${RESULTS_DIR}/compile.log"

log "[3/6] Verify correctness"
"./${BIN}" verify "${VERIFY_N}" "${VERIFY_ITERS}" > "${RESULTS_DIR}/verify_stdout.txt" 2> "${RESULTS_DIR}/verify_stderr.txt"

log "[4/6] Run timing benchmarks on synthetic inputs"
"./${BIN}" bench "${BENCH_RUNS}" > "${RESULTS_DIR}/random.csv" 2> "${RESULTS_DIR}/random.log"
"./${BIN}" bench_struct "${BENCH_RUNS}" > "${RESULTS_DIR}/structured.csv" 2> "${RESULTS_DIR}/structured.log"

log "[5/6] Run timing benchmarks on real files"
if [[ ${#REAL_FILES[@]} -gt 0 ]]; then
  "./${BIN}" bench_files "${BENCH_RUNS}" "${MAXLEN}" "${REAL_FILES[@]}" > "${RESULTS_DIR}/real.csv" 2> "${RESULTS_DIR}/real.log"
else
  printf 'dataset,param,n,lce_nss_us,lce_ngs_us,recover_nss_us,recover_ngs_us,ratio\n' > "${RESULTS_DIR}/real.csv"
  log "[warn] no real files available, created empty real.csv"
fi

log "[6/6] Run profiling benchmarks"
if [[ "${DO_PROFILE}" == "1" ]]; then
  "./${BIN}" bench_profile "${PROFILE_RUNS}" > "${RESULTS_DIR}/random_profile.csv" 2> "${RESULTS_DIR}/random_profile.log"
  "./${BIN}" bench_struct_profile "${PROFILE_RUNS}" > "${RESULTS_DIR}/structured_profile.csv" 2> "${RESULTS_DIR}/structured_profile.log"
  if [[ ${#REAL_FILES[@]} -gt 0 ]]; then
    "./${BIN}" bench_files_profile "${PROFILE_RUNS}" "${MAXLEN}" "${REAL_FILES[@]}" > "${RESULTS_DIR}/real_profile.csv" 2> "${RESULTS_DIR}/real_profile.log"
  else
    printf 'dataset,param,n,lce_nss_us,lce_ngs_us,recover_nss_us,recover_ngs_us,ratio,nss_extend_calls,ngs_extend_calls,nss_fast_returns,ngs_fast_returns,nss_reuses,ngs_reuses,nss_while_iters,ngs_while_iters,nss_suffix_links,ngs_suffix_links,nss_char_cmps,ngs_char_cmps,nss_assignments,ngs_assignments,nss_cleanup,ngs_cleanup\n' > "${RESULTS_DIR}/real_profile.csv"
  fi
else
  log "[skip] profiling disabled"
fi

log "[done] Outputs in ${RESULTS_DIR}"
log "        random.csv, structured.csv, real.csv"
if [[ "${DO_PROFILE}" == "1" ]]; then
  log "        random_profile.csv, structured_profile.csv, real_profile.csv"
fi
