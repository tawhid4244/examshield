#!/usr/bin/env bash
# Unit tests: live alerts (server/watch.sh) and answer spooling (submit.cgi + spoold.sh).

test_watch_alerts_only_blocked_sites_once() {
  write_server_conf
  echo "docs.google.com" >"$ES_ROOT/etc/examshield/allowed.list"
  # shellcheck source=../../server/watch.sh
  source "$REPO/server/watch.sh"
  load_config
  R_PCS="$(pcs_read)"
  mkdir -p "$ES_LOG"
  local out
  out="$(
    watch_line "Dec  4 10:05:01 dnsmasq[812]: query[A] docs.google.com from 10.10.10.101"
    watch_line "Dec  4 10:06:30 dnsmasq[812]: query[A] chat.openai.com from 10.10.10.102"
    watch_line "Dec  4 10:06:31 dnsmasq[812]: query[A] chat.openai.com from 10.10.10.102"
    watch_line "Dec  4 10:06:30 dnsmasq[812]: config chat.openai.com is NXDOMAIN"
  )"
  assert_contains "$out" "[ALERT] 10:06:30  pc-02 (10.10.10.102) tried: chat.openai.com"
  assert_not_contains "$out" "docs.google.com" "allowed site = no alert"
  assert_eq "1" "$(grep -c ALERT <<<"$out")" "same PC + site only once per 30 s"
  assert_contains "$(cat "$ES_LOG/alerts.log")" ",pc-02,10.10.10.102,A,chat.openai.com"
}

# run_cgi <method> <body> : run submit.cgi like nginx/fcgiwrap does.
run_cgi() {
  printf '%s' "$2" | REQUEST_METHOD="$1" CONTENT_LENGTH="${#2}" REMOTE_ADDR="10.10.10.103" \
    bash "$REPO/server/submit.cgi"
}

test_submit_cgi_puts_answer_in_spool_with_arrival_time() {
  mkdir -p "$ES_ROOT/var/spool/examshield/incoming"
  local out files
  out="$(run_cgi POST "id=221-15-1&q1=b")"
  assert_contains "$out" "Content-Type: text/html"
  assert_contains "$out" "Official submit time:"
  mapfile -t files < <(find "$ES_ROOT/var/spool/examshield/incoming" -name '*.sub')
  assert_eq "1" "${#files[@]}"
  [[ "$(basename "${files[0]}")" =~ ^[0-9]+\.[0-9]+-[0-9]+\.sub$ ]] || fail_test "name must start with the arrival time"
  assert_eq "10.10.10.103" "$(head -1 "${files[0]}")"
  assert_eq "id=221-15-1&q1=b" "$(sed -n 2p "${files[0]}")"
  # GET or an empty body is refused, nothing new in the spool
  assert_contains "$(run_cgi GET "")" "Submit button"
  assert_contains "$(run_cgi POST "")" "empty or too large"
  assert_eq "1" "$(find "$ES_ROOT/var/spool/examshield/incoming" -name '*.sub' | wc -l | tr -d ' ')"
}

test_despooler_saves_oldest_first_at_steady_rate_and_keeps_arrival_time() {
  write_server_conf
  echo "SPOOL_RATE=2" >>"$ES_ROOT/etc/examshield/examshield.conf"
  local in="$ES_ROOT/var/spool/examshield/incoming"
  mkdir -p "$in"
  # three answers that arrived in the same second (written in a mixed order)
  printf '10.10.10.102\nq1=a\n' >"$in/1765000000.300000000-12.sub"
  printf '10.10.10.101\nq1=b,x\n' >"$in/1765000000.100000000-11.sub"
  printf '10.10.10.103\nq1=c\n' >"$in/1765000000.200000000-13.sub"
  bash "$REPO/server/spoold.sh" once
  local csv="$ES_ROOT/var/lib/examshield/submissions.csv"
  assert_eq "3" "$(wc -l <"$csv" | tr -d ' ')" "header + only SPOOL_RATE=2 answers per batch"
  assert_contains "$(sed -n 2p "$csv")" ",pc-01,10.10.10.101,q1=b_x,"
  assert_contains "$(sed -n 3p "$csv")" ",pc-03,10.10.10.103,q1=c,"
  # official time = arrival time from the file name, not the save time
  assert_contains "$(sed -n 2p "$csv")" "$(date -d @1765000000.1 '+%F %T').100,"
  bash "$REPO/server/spoold.sh" once
  assert_contains "$(sed -n 4p "$csv")" ",pc-02,10.10.10.102,q1=a,"
  assert_eq "0" "$(find "$in" -name '*.sub' | wc -l | tr -d ' ')"
  assert_eq "3" "$(find "$ES_ROOT/var/spool/examshield/done" -name '*.sub' | wc -l | tr -d ' ')"
  assert_contains "$(bash "$REPO/server/examctl" submissions)" "q1=a"
}
