# Troubleshooting

| Problem | Check / fix |
|---|---|
| dnsmasq does not start: "address already in use" | Another program uses port 53 on the lab address. `sudo ss -lunp 'sport = :53'`. Our config uses `bind-interfaces` + only the lab card; make sure `LAB_NIC` in `/etc/examshield/examshield.conf` is right, then `sudo systemctl restart dnsmasq`. |
| Server lost its own DNS | `resolvectl status` should still show the upstream DNS. ExamShield never disables systemd-resolved. |
| Lab PCs get no IP (central mode) | VirtualBox: lab PC adapter = Internal Network `examnet`, server adapter 2 = same name. `journalctl -u dnsmasq` shows DHCP requests. `ip a` on the server: lab card has 10.10.10.1. |
| Lab PCs have no internet in normal mode | `sysctl net.ipv4.ip_forward` = 1; `sudo nft list table inet examshield` has the `masquerade` rule with the right internet card. If UFW is active, allow forwarding or disable it. |
| Lab PC install: "Wrong pairing code" | `sudo examctl pair-code` on the server. |
| Lab PC install: "Cannot reach the server" | Ping the server IP; `curl http://<server>/portal/`; nginx running? |
| `examctl check`: UNREACHABLE | PC off, wrong IP in `examctl list`, SSH not running on the PC (`systemctl status ssh`), or the PC was reinstalled (old host key: `sudo ssh-keygen -f /etc/examshield/ssh/known_hosts -R <ip>`). |
| `examctl check`: NOT READY (student has sudo) | On the PC: `sudo gpasswd -d student sudo`. |
| `examctl check`: NOT READY (sudo users: X) | Remove X from sudo, or add X to `LOCAL_ADMINS` in the PC's config. |
| Allowed site loads but looks broken | `sudo examctl test-site <url>` and allow the suggested domains. New sub-domains need up to ~40 s (allowlist sync). |
| A PC stays locked after the exam | It was offline during `stop --force`: it unlocks within 30 s once it reaches the server. Or on the PC: `sudo examshield-agent unlock`. |
| Pen drive still works in exam mode | It was mounted before `start`, so the module could not be unloaded. Remove it once; re-plugging is blocked. |
| Report has no DNS data | dnsmasq log file permissions: `ls -l /var/log/examshield/dnsmasq.log` (owner dnsmasq). |
| Files show `\r` errors (`$'\r': command not found`) | Windows line endings. Use the release archive or `git config core.autocrlf false` and re-checkout. `bash tools/check.sh` finds them. |
| "Permission denied" running scripts | `chmod +x examshield-install` (the installer fixes the rest). |
