# Viva cheat sheet – 25 likely questions

1. **What does ExamShield do?** It puts every lab PC into exam mode with one command: only exam sites work, USB storage and chat apps are blocked, and everything is logged.
2. **Why Linux?** Linux gives full control at the OS level (kernel modules, firewall, users, systemd) with free, scriptable tools.
3. **Why block at the OS/network level and not in the browser?** A browser extension can be removed or bypassed with another browser; the kernel firewall applies to every program.
4. **Why both DNS blocking and a firewall?** DNS alone is bypassed with an IP address or another DNS server; the firewall alone cannot know a website's IPs. DNS decides the names, the firewall enforces the IPs.
5. **How do the allowed IPs reach the firewall?** dnsmasq's `nftset=` option puts every IP it returns for an allowed domain into an nftables set.
6. **What is NXDOMAIN?** The DNS answer "this name does not exist". Non-allowed sites get it in exam mode.
7. **How is 8.8.8.8 blocked?** The lab PC firewall only allows DNS to our server; packets to 8.8.8.8 port 53 are dropped and logged.
8. **How are VPN and DNS-over-HTTPS blocked?** They need a connection to an outside IP that is not in the allow set, so the firewall drops it.
9. **What does fail-closed mean?** If something breaks (server down), the PCs stay locked instead of opening up.
10. **How does USB blocking work?** `install usb_storage /bin/false` in modprobe.d makes loading the USB storage kernel module fail. Keyboards/mice use HID, a different module.
11. **How are chat apps stopped?** A systemd service checks the process list every 2 s and sends SIGKILL to blacklisted names, logging each kill.
12. **Why can't the student undo it?** The student account is not in the sudo group, so it cannot change the firewall, modules or services – all need root.
13. **What if the student reboots?** The modprobe file stays, and the systemd repair timer re-applies the full lock a few seconds after boot.
14. **What is self-repair?** A timer every 30 s checks firewall, USB rule, app blocker and DNS; if anything is missing, it locks again.
15. **How does the server control the PCs?** SSH with a key pair, as user `examadmin`, who may run only `examshield-agent` with sudo.
16. **How is pairing secured?** A random code per install; the PC downloads the server's public key with it. Wrong code → 404. Only a public key travels, so it is safe on a trusted lab network (limitation: plain HTTP).
17. **How do you handle 25 PCs quickly?** Parallel background jobs (`&`, `wait -n`) with a limit (`MAX_PARALLEL`) and an SSH timeout; one dead PC does not block the others.
18. **What are central and LAN mode?** Central: our server is the lab's gateway (DHCP, DNS, NAT, firewall). LAN: PCs stay on the university network; our server only gives DNS and each PC's own firewall blocks.
19. **Why no database?** The data is small; text/CSV files are simpler to explain and inspect. CSV can be imported into MySQL or Excel if needed.
20. **What is in the report?** Attendance (from `last`/wtmp), blocked DNS lookups, firewall drops, USB attempts and killed apps, per PC, as CSV and HTML.
21. **What are the limitations?** Phones/mobile data, a second hidden device, plain-HTTP pairing, and allowing `docs.google.com` also allows other Google Docs.
22. **What if the server crashes during the exam?** Lab PCs stay locked (fail-closed); in central mode they also lose internet. The teacher can unlock a PC locally with `sudo examshield-agent unlock`.
23. **How did you test it without a lab?** On Windows: 63 unit tests with fake system commands (mocks) and dry-run mode. On Linux VMs: an integration matrix of 12 cheating attempts and a 25-PC scale test.
24. **Which OS topics does it use?** Processes and signals, kernel modules, users/groups and permissions, sudo, systemd services and timers, udev; networking: DNS, DHCP, NAT, routing, firewall.
25. **Which part is your own work?** The whole design and all scripts (installer, examctl, agent, firewall rules, report, tests); we use standard Ubuntu tools (nftables, dnsmasq, nginx, OpenSSH, systemd) as building blocks.

## Extra: CPU scheduling (course topic, F31)
26. **Where do you use CPU scheduling?** The parallel engine. Each SSH job to a lab PC is a process, the `MAX_PARALLEL` slots are the CPUs, and the PC's time from the last run is its burst time. Jobs start in SJF order.
27. **Why SJF and not FCFS?** SJF gives the lowest average waiting time, so most PCs are locked earlier. `examctl sched-report` shows the numbers on real data. FCFS is still available (`SCHED_POLICY="fcfs"`).
28. **How do you know the burst time before the job runs?** We estimate it from the previous run, like an OS predicts the next CPU burst from past bursts. Every `check`, `start` and `status` updates `burst-times.txt`.
29. **Is SJF a kind of priority scheduling?** Yes. SJF is priority scheduling where the priority is the (predicted) burst time: shorter job = higher priority.
30. **Why not Round Robin?** Round Robin needs preemption. An SSH command cannot be paused and resumed, so our engine is non-preemptive. We only calculate Round Robin in the report, for comparison.
31. **Can SJF starve a PC?** No. All jobs are known at the start and each finishes or times out after `SSH_TIMEOUT`; no new short jobs keep arriving. A dead PC simply goes last next time.
32. **Why no deadlock or page-replacement algorithm?** Our jobs never hold one resource while waiting for another, and we do not manage memory. Adding them would be fake; the timeout is our protection against waiting forever.
33. **What are EP1, EP2, EP3 in your project?** EP1: the report normalizes four different log formats into one CSV. EP2: fast average lock vs short total time vs dead PCs – compared with FCFS/SJF/RR. EP3: our own mapping of the lab to a scheduling problem. See `docs/COURSE_MAPPING.md`.
