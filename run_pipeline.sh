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
BORDER_RUNS="${BORDER_RUNS:-3}"
MAXLEN="${MAXLEN:-5000000}"
DO_PROFILE="${DO_PROFILE:-1}"

mkdir -p "$DATA_DIR" "$RESULTS_DIR"

log() {
  printf '%s\n' "$*"
}

collect_real_files() {
  REAL_FILES=()
  for f in english.txt dna.txt bible.txt e.coli world192.txt; do
    if [[ -f "${DATA_DIR}/${f}" ]]; then
      REAL_FILES+=("${DATA_DIR}/${f}")
    fi
  done
}

collect_real_files

log "[config] ROOT_DIR=${ROOT_DIR}"
log "[config] RESULTS_DIR=${RESULTS_DIR}"
log "[config] VERIFY_N=${VERIFY_N} VERIFY_ITERS=${VERIFY_ITERS}"
log "[config] BENCH_RUNS=${BENCH_RUNS} PROFILE_RUNS=${PROFILE_RUNS} BORDER_RUNS=${BORDER_RUNS}"
log "[config] MAXLEN=${MAXLEN} DO_PROFILE=${DO_PROFILE}"

log "[1/7] Download datasets"
python3 "${PYDL}" --outdir "${DATA_DIR}" 2>"${RESULTS_DIR}/download_stderr.txt" | tee "${RESULTS_DIR}/download_stdout.txt"
collect_real_files

log "[2/7] Compile benchmark"
g++ -std=c++17 -O3 -march=native -DNDEBUG "${SRC}" -o "${BIN}" 2>"${RESULTS_DIR}/compile.log"

log "[3/7] Verify correctness"
"./${BIN}" verify "${VERIFY_N}" "${VERIFY_ITERS}" > "${RESULTS_DIR}/verify_stdout.txt" 2> "${RESULTS_DIR}/verify_stderr.txt"

log "[4/7] Run timing benchmarks on random and structured inputs"
"./${BIN}" bench "${BENCH_RUNS}" > "${RESULTS_DIR}/random.csv" 2> "${RESULTS_DIR}/random.log"
"./${BIN}" bench_struct "${BENCH_RUNS}" > "${RESULTS_DIR}/structured.csv" 2> "${RESULTS_DIR}/structured.log"

log "[5/7] Run timing benchmarks on real files"
if [[ ${#REAL_FILES[@]} -gt 0 ]]; then
  "./${BIN}" bench_files "${BENCH_RUNS}" "${MAXLEN}" "${REAL_FILES[@]}" > "${RESULTS_DIR}/real.csv" 2> "${RESULTS_DIR}/real.log"
else
  printf 'dataset,param,n,lce_nss_us,lce_ngs_us,recover_nss_us,recover_ngs_us,ratio\n' > "${RESULTS_DIR}/real.csv"
  log "[warn] no real files available, created empty real.csv"
fi

log "[6/7] Run dedicated border-heavy experiment"
"./${BIN}" bench_border "${BORDER_RUNS}" > "${RESULTS_DIR}/border.csv" 2> "${RESULTS_DIR}/border.log"
"./${BIN}" bench_border_profile "${BORDER_RUNS}" > "${RESULTS_DIR}/border_profile.csv" 2> "${RESULTS_DIR}/border_profile.log"

log "[7/7] Run profiling benchmarks"
if [[ "${DO_PROFILE}" == "1" ]]; then
  "./${BIN}" bench_profile "${PROFILE_RUNS}" > "${RESULTS_DIR}/random_profile.csv" 2> "${RESULTS_DIR}/random_profile.log"
  "./${BIN}" bench_struct_profile "${PROFILE_RUNS}" > "${RESULTS_DIR}/structured_profile.csv" 2> "${RESULTS_DIR}/structured_profile.log"
  if [[ ${#REAL_FILES[@]} -gt 0 ]]; then
    "./${BIN}" bench_files_profile "${PROFILE_RUNS}" "${MAXLEN}" "${REAL_FILES[@]}" > "${RESULTS_DIR}/real_profile.csv" 2> "${RESULTS_DIR}/real_profile.log"
  else
    printf 'dataset,param,n,lce_nss_us,lce_ngs_us,recover_nss_us,recover_ngs_us,ratio\n' > "${RESULTS_DIR}/real_profile.csv"
  fi
else
  log "[skip] profiling disabled"
fi

log "[done] Outputs in ${RESULTS_DIR}"
log "        random.csv, structured.csv, real.csv, border.csv, border_profile.csv"
if [[ "${DO_PROFILE}" == "1" ]]; then
  log "        random_profile.csv, structured_profile.csv, real_profile.csv"
fi

