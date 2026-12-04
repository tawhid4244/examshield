# Screenshots for the lab report

Take these during Phase 2 (save as `docs/img/NN-name.png`).

1. VirtualBox network settings: server (NAT + Internal `examnet`), lab PC (Internal `examnet`).
2. Server install summary with the pairing code.
3. Lab PC install summary (PC name + IP).
4. Lab PC install with a wrong code → "Wrong pairing code".
5. `sudo examctl discover` and `sudo examctl check` (all READY).
6. `sudo examctl start --lab 504 --allow-preset demo-portal` (the 5 coloured steps).
7. Lab PC browser: demo portal opens.
8. Lab PC browser: google.com fails (DNS error).
9. Lab PC terminal: `nslookup google.com 8.8.8.8` timeout; `curl https://1.1.1.1` fails.
10. Lab PC: `sudo` as student denied.
11. Chat app killed + line in `/var/log/examshield/violations.csv`.
12. Pen drive attached but not mounted + `USB_STORAGE` violation.
13. `sudo nft list ruleset` on the lab PC (table `examshield_pc`).
14. `sudo examctl status` after a lab PC reboot (still exam / ok).
15. `tests/integration/run_matrix.sh` output: 12 PASS.
16. `tests/integration/scale_test.sh` output.
17. `sudo examctl stop` → `EXAM MODE: OFF`.
18. HTML report in the browser.
19. Teacher menu (`sudo examshield`).
20. `bash tools/check.sh` → CHECK PASSED (unit tests).
