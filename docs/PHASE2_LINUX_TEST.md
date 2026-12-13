# PHASE 2 – real Linux test plan

> **Physical-PC setup (user, 2026-12-05):** Linux Mint PC = teacher server + Claude Code, **LAN mode**, second
> machine = lab PC. See the last section of `docs/HANDOFF.md` – it replaces the VirtualBox steps below.

Run inside the **Ubuntu 24.04 server VM** (with Claude Code: "Read CLAUDE.md and run PHASE 2").
Fix every bug in the source, re-run `bash tools/check.sh`, rebuild the release.

## 0. Environment
```bash
ip -br addr; ip route; ping -c1 8.8.8.8          # NAT adapter has internet
cd examshield-1.0.0 && bash tools/check.sh       # unit tests also pass on Linux
```

## 1. Install
1. Server: `sudo ./examshield-install --role server --mode central --lab 504`
   - check: `systemctl status dnsmasq nginx`, `sudo nft list ruleset`, `curl http://10.10.10.1/portal/`,
     `resolvectl status` (server DNS still works), `curl -I http://10.10.10.1/examshield/pair/0000-00/server.pub` → 404.
2. Each lab PC: `wget -nv -O- http://10.10.10.1/examshield/join.sh | sudo bash -s <code>`
   (or `sudo ./examshield-install --role client --server 10.10.10.1 --code <code>`)
   - wrong code first → must print "Wrong pairing code".
3. `sudo examctl discover && sudo examctl check` → all READY.

## 2. Exam mode
```bash
sudo examctl start --lab 504 --allow-preset demo-portal
sudo tests/integration/run_matrix.sh es-pc1            # all 12 PASS (ends with examctl stop)
sudo tests/integration/run_matrix.sh es-pc1 --mode normal   # proves blocking comes from ExamShield
```
Manual checks on the lab PC while locked: browser → portal opens, google.com fails;
`sudo nft list table inet examshield_pc`; `cat /var/log/examshield/violations.csv`.

## 3. Reboot + stop
- `examctl start …`, reboot es-pc1 → after login still blocked (`examctl status` shows exam/ok).
- `sudo examctl stop` → internet works on the PC.
- `stop --force` test: power off es-pc2, `examctl stop` must refuse, `stop --force` works, power on es-pc2 → it unlocks itself within ~30 s.

## 4. Scale, report, menu
```bash
sudo tests/integration/scale_test.sh        # check + start < 30 s, fakes UNREACHABLE
sudo examctl sched-report                    # FCFS / SJF / RR on the real measured job times (F31)
sudo examctl report                          # open the printed report.html / http://10.10.10.1/examshield/report/latest/report.html
sudo examshield                              # walk every menu item
```

## 5. USB (manual, needs the user)
Start exam → attach a pen drive to es-pc1 (VirtualBox Devices → USB) → it must not mount;
`violations.csv` has a `USB_STORAGE` line; `examctl stop` → pen drive works again (re-plug).

## 6. LAN mode (if time)
`sudo ./examshield-install --uninstall`, then `--mode lan` → `examctl start` → confirm the lab PC firewall alone blocks, and `systemctl cat dnsmasq` / config has **no** `dhcp-range`.

## Things most likely to need fixes (watch these)
- dnsmasq whitelist syntax (D3) and `nftset=` permission (dnsmasq needs CAP_NET_ADMIN; it runs as root then drops privileges – check `journalctl -u dnsmasq`).
- dnsmasq log file permissions (`/var/log/examshield/dnsmasq.log`, owner dnsmasq).
- `resolvectl` interface name on lab PCs; netplan with NetworkManager on Desktop images.
- Agent `selftest app` uses `runuser`; `selftest dns-direct` needs `dig` (bind9-dnsutils, installed by the client installer).

Record results in `docs/FEATURE_CHECKLIST.md` (Phase 2 column).
