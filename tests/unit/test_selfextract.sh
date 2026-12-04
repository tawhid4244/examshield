#!/usr/bin/env bash
# Unit tests: the one-file installer (tools/make-selfextract.sh + selfextract-header.sh).
# Uses a tiny fake program whose "examshield-install" just prints its arguments.

make_fake_run() {
  mkdir -p "$TEST_TMP/src/examshield-9.9.9"
  cat >"$TEST_TMP/src/examshield-9.9.9/examshield-install" <<'EOF'
#!/usr/bin/env bash
echo "INSTALLER CALLED WITH: $*"
EOF
  echo "hello" >"$TEST_TMP/src/examshield-9.9.9/README.md"
  tar -C "$TEST_TMP/src" -czf "$TEST_TMP/prog.tar.gz" examshield-9.9.9
  bash "$REPO/tools/make-selfextract.sh" "$TEST_TMP/prog.tar.gz" "$TEST_TMP/es.run" 9.9.9 >/dev/null
}

test_run_file_extracts() {
  make_fake_run
  bash "$TEST_TMP/es.run" --extract "$TEST_TMP/out" >/dev/null
  assert_eq "hello" "$(cat "$TEST_TMP/out/README.md")"
  [[ -f "$TEST_TMP/out/examshield-install" ]] || fail_test "installer not unpacked"
}

test_run_file_passes_options_to_installer() {
  make_fake_run
  local out
  out="$(bash "$TEST_TMP/es.run" --dry-run --role client --server 10.10.10.1 --code 4829-13)"
  assert_contains "$out" "INSTALLER CALLED WITH: --dry-run --role client --server 10.10.10.1 --code 4829-13"
  assert_contains "$(bash "$TEST_TMP/es.run" --help)" "ONE-FILE installer"
  assert_contains "$(bash "$TEST_TMP/es.run" --help)" "examshield-9.9.9.run"
}

test_run_file_detects_damage() {
  make_fake_run
  # change one payload character
  sed -i '$ s/^./Z/' "$TEST_TMP/es.run"
  local out
  out="$(bash "$TEST_TMP/es.run" --extract "$TEST_TMP/out" 2>&1)" && fail_test "damaged file accepted"
  assert_contains "$out" "damaged"
}

test_run_file_survives_windows_line_endings() {
  make_fake_run
  # A Windows editor may add CR to the payload lines; tr -d '\r' removes them.
  local start
  start="$(awk '/^__EXAMSHIELD_PAYLOAD__$/ { print NR + 1; exit }' "$TEST_TMP/es.run")"
  sed -i "${start},\$ s/\$/\r/" "$TEST_TMP/es.run"
  bash "$TEST_TMP/es.run" --extract "$TEST_TMP/out" >/dev/null
  assert_eq "hello" "$(cat "$TEST_TMP/out/README.md")"
}
