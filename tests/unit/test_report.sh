#!/usr/bin/env bash
# Unit tests: report/make_report.sh - CSV + HTML from fixture logs.

load_report() {
  load_lib
  # shellcheck source=../../report/make_report.sh
  source "$REPO/report/make_report.sh"
  R_ID="20261204-100000"
  R_LAB="504"
  R_START="$(date -d '2026-12-04T10:00:00+06:00' +%s)"
  R_END="$(date -d '2026-12-04T11:00:00+06:00' +%s)"
  R_ALLOWED="docs.google.com,gstatic.com"
  R_PCS=$'pc-01 10.10.10.101 -\npc-02 10.10.10.102 -'
  OUT="$TEST_TMP/out"
  mkdir -p "$OUT/raw"
  cp "$FIX/report/pc-01.out" "$OUT/raw/pc-01.out"
  echo 0 >"$OUT/raw/pc-01.rc"
  echo 255 >"$OUT/raw/pc-02.rc"
  : >"$OUT/raw/pc-02.out"
  cp "$FIX/report/dnsmasq.log" "$OUT/raw/dnsmasq.log"
  cp "$FIX/report/gateway.log" "$OUT/raw/gateway.log"
}

test_report_csv_files() {
  load_report
  build_report "$OUT"
  assert_file_eq "$FIX/report/expected/attendance.csv" "$(cat "$OUT/attendance.csv")"
  assert_file_eq "$FIX/report/expected/violations.csv" "$(cat "$OUT/violations.csv")"
  assert_file_eq "$FIX/report/expected/dns_blocked.csv" "$(cat "$OUT/dns_blocked.csv")"
  assert_file_eq "$FIX/report/expected/fw_drops.csv" "$(cat "$OUT/fw_drops.csv")"
  assert_file_eq "$FIX/report/expected/summary.csv" "$(cat "$OUT/summary.csv")"
}

test_report_html() {
  load_report
  build_report "$OUT"
  local html
  html="$(cat "$OUT/report.html")"
  assert_contains "$html" "<title>ExamShield report - lab 504</title>"
  assert_contains "$html" "<th>pc</th><th>user</th>"
  assert_contains "$html" "<td>chat.openai.com</td>"
  assert_contains "$html" "Session 20261204-100000"
  assert_not_contains "$html" "@SECTIONS@"
  assert_not_contains "$html" "<script"
  assert_contains "$html" "&lt;b&gt;" "HTML is escaped"
}

test_report_parsers() {
  load_report
  assert_eq "8.8.8.8" "$(kfield 'x EXAMSHIELD-PC-DROP IN= OUT=enp0s3 SRC=10.10.10.101 DST=8.8.8.8 PROTO=UDP DPT=53' DST)"
  assert_eq "pc-02" "$(ip_to_pc 10.10.10.102)"
  assert_eq "10.9.9.9" "$(ip_to_pc 10.9.9.9)"
  assert_eq "a;b" "$(csv_clean 'a,b')"
}
