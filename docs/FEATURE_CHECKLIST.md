# Feature checklist (F01 – F33)

Phase 1 = Windows (Git Bash, mocks). Phase 2 = real Ubuntu 24.04 VMs.
✅ built + unit-tested · ⚠️ built, needs real Linux to prove · ⏳ not yet run

| ID | Feature | Files | Unit tests | Phase 1 | Phase 2 |
|---|---|---|---|---|---|
| F01 | Single installer, role menu, flags, idempotent, summary | `examshield-install` | test_install: flag_parsing, flag_validation, *_plan_dry_run | ✅ (dry-run) ⚠️ real install | ⏳ |
| F02 | Network mode central / LAN (netplan, forwarding, NAT, DHCP only on lab NIC; LAN = DNS only) | `server/install-server.sh`, `server/firewall-gateway.sh`, `server/dnsmasq/render.sh` | test_install: server_install_plan_dry_run_central, server_lan_mode_has_no_dhcp_no_nat; test_rules: dnsmasq_configs | ✅ ⚠️ | ⏳ |
| F03 | Pairing: random code, key pair, published key, 404 on wrong code, examadmin key-only, restricted sudoers; one-line lab PC install (D23) | `server/pairing.sh`, `server/join.sh`, `client/install-client.sh` | test_install: pair_code_format, client_wrong_code_gives_clear_error, sudoers_line_is_restricted, client_install_plan, server_publishes_one_line_lab_pc_installer, join_script_is_rendered_and_checks_input | ✅ ⚠️ | ⏳ |
| F04 | Discovery (leases / LAN scan) + pcs.list + add/remove | `server/examctl`, `common/lib.sh` | test_lib: pcs_list_read_add_remove; test_examctl: add_remove_list_discover | ✅ | ⏳ |
| F05 | One config file (600) + presets | `config/examshield.conf.example`, `config/presets/*.list`, `common/lib.sh` | test_lib: config_*, set_config_value, preset_expansion | ✅ | ⏳ |
| F06 | Central gateway: dnsmasq DHCP+DNS, portal name, NAT, resolved conflict | `server/dnsmasq/render.sh`, `server/firewall-gateway.sh` | test_rules: dnsmasq_configs, fw_gateway_rulesets | ✅ ⚠️ | ⏳ |
| F07 | DNS whitelist, NXDOMAIN, log-queries, nftset | `server/dnsmasq/render.sh` | test_rules: dnsmasq_configs | ✅ ⚠️ (D3) | ⏳ |
| F08 | Gateway firewall (forward allowlist, EXAMSHIELD-DROP) | `server/firewall-gateway.sh` | test_rules: fw_gateway_rulesets | ✅ ⚠️ | ⏳ |
| F09 | Lab PC firewall (both modes), DNS to server, allow-ips pull, fail-closed | `client/firewall-pc.sh`, `client/examshield-agent` | test_rules: fw_pc_exam_ruleset, fw_apply_calls_nft; test_agent: lock_*, fail_closed | ✅ ⚠️ | ⏳ |
| F10 | --allow, --allow-preset, allow/disallow/allowed, test-site, validation | `server/examctl` | test_examctl: allow_*, start_rejects_bad_input, test_site_*; test_lib: parse_sites | ✅ | ⏳ |
| F11 | USB storage block (modprobe.d, unload, udev log, unlock) | `client/examshield-agent`, `client/udev/` | test_agent: lock_writes_everything, unlock_restores, usb_event_logs_violation | ✅ ⚠️ | ⏳ (needs real pen drive) |
| F12 | App blocker service (2 s loop, kill + log) | `client/examshield-agent`, `client/systemd/examshield-appblock.service` | test_agent: appblock_kills_and_logs | ✅ ⚠️ | ⏳ |
| F13 | Student account policy (exists, no sudo; check fails otherwise) | `client/install-client.sh`, agent `status`, examctl `check_verdict` | test_agent: status_and_student_sudo; test_examctl: check_* | ✅ | ⏳ |
| F14 | Self-repair timer (30 s + boot) | `client/systemd/examshield-repair.*`, agent `repair` | test_agent: repair_restores_missing_firewall, repair_unlocks_when_server_says_normal | ✅ ⚠️ | ⏳ |
| F15 | examctl check (table, READY/NOT READY/UNREACHABLE, clock) | `server/examctl` | test_examctl: check_table_and_summary, check_verdict_logic | ✅ | ⏳ |
| F16 | examctl start (5-step output, session) | `server/examctl` | test_examctl: start_output_format, start_all_ok_* | ✅ | ⏳ |
| F17 | examctl stop (--only, --force) | `server/examctl` | test_examctl: stop_needs_force_when_unreachable, stop_only_keeps_exam | ✅ | ⏳ |
| F18 | examctl status | `server/examctl` | test_examctl: status_output | ✅ | ⏳ |
| F19 | Parallel engine (MAX_PARALLEL, SSH_TIMEOUT, total time) | `common/lib.sh` | test_parallel: all 3 | ✅ | ⏳ (scale_test.sh) |
| F20 | Logging (server/agent/violations/sessions) | `common/lib.sh`, agent, examctl | test_agent: appblock/usb; test_examctl: start_output_format (session) | ✅ | ⏳ |
| F21 | examctl report (CSV + HTML, published) | `report/make_report.sh`, `report/template.html` | test_report: all 3 (fixtures) | ✅ | ⏳ |
| F22 | Demo exam portal | `server/portal/index.html`, `server/nginx/examshield.conf` | (static file; nginx -t in Phase 2) | ✅ | ⏳ |
| F23 | Teacher whiptail menu + select fallback | `server/examshield` | bash -n + shellcheck (interactive) | ⚠️ | ⏳ |
| F24 | Uninstall + emergency unlock | `server/install-server.sh`, `client/install-client.sh`, agent `unlock` | test_install: uninstall_plans; test_agent: unlock_restores | ✅ ⚠️ | ⏳ |
| F25 | Dry-run / mock mode | `common/lib.sh` (`run_cmd`, `write_file`, `ES_ROOT`), `tests/mocks/` | test_lib: run_cmd_dry_run, mock_bin_is_first_in_path | ✅ | n/a |
| F26 | Tests (unit, integration matrix, scale, check.sh) | `tests/`, `tools/check.sh` | 65 unit tests; integration scripts bash -n + shellcheck | ✅ unit / ⚠️ integration | ⏳ |
| F27 | Release package (.tar.gz, .zip, one-file .run, SHA256SUMS, LF, chmod) | `tools/make-release.sh`, `tools/make-selfextract.sh`, `tools/selfextract-header.sh`, `.gitattributes`, `VERSION` | check.sh step 5; test_selfextract (4) | ✅ | ⏳ |
| F28 | Documentation | `README.md`, `docs/*.md` | — | ✅ | ⏳ update |
| F29 | Explainability rules (Bash only, headers, comments, --help, set -euo pipefail) | all scripts | check.sh (bash -n, shellcheck) | ✅ | n/a |
| F30 | Security basics (no secrets, random code, perms, key-only, restricted sudo, input validation) | all | test_lib: validation; test_examctl: start_rejects_bad_input; test_agent: lock_rejects_bad_ips | ✅ | ⏳ |
| F31 | CPU scheduling of per-PC jobs (SJF/FCFS order, measured burst times) + `examctl sched-report` (FCFS / SJF / RR analysis) – course EP2/EP3 | `common/lib.sh` (`sched_order`, `burst_save`, `parallel_run`), `server/scheduler.sh`, `server/examctl` | test_scheduler (7): textbook 24/3/3 values, RR quantum, slots, SJF dispatch order, burst file, examctl sched-report | ✅ | ⏳ |
| F32 | Live alerts for the teacher: `examctl watch` / menu "Live alerts" (blocked website the moment a PC tries it, bell, `alerts.log`) | `server/watch.sh`, `server/examctl`, `server/examshield` | test_live: blocked vs allowed, 30 s de-duplication, alerts.log | ✅ | ⏳ |
| F33 | Answer spooling: exact submit time for many students at once (`submit.cgi` → spool folder → `spoold.sh` at SPOOL_RATE/s → `submissions.csv`), `examctl submissions` | `server/submit.cgi`, `server/spoold.sh`, `server/systemd/examshield-spoold.service`, `server/nginx/examshield.conf`, `server/portal/index.html` | test_live: CGI intake + input checks, despooler order + rate + arrival time; test_install (fcgiwrap, spoold) | ✅ | ⏳ |
