# Install guide

## 1. VirtualBox lab on a Windows PC

| VM | RAM | Disk | Network |
|---|---|---|---|
| `es-server` (Ubuntu 24.04, Server or Desktop) | 2–4 GB | 20 GB | **Adapter 1: NAT** (internet) · **Adapter 2: Internal Network, name `examnet`** |
| `es-pc1` (Ubuntu 24.04 Desktop) | 2 GB | 20 GB | **Adapter 1: Internal Network `examnet`** only |
| `es-pc2`, `es-pc3` (optional) | 2 GB | 20 GB | same as es-pc1 |

Minimum 1 server + 1 lab PC; recommended 1 + 3.

- Install Ubuntu on `es-pc1` once, then **clone** it (Machine → Clone → "Generate new MAC addresses for all network adapters"). After cloning, change the hostname: `sudo hostnamectl set-hostname es-pc2`.
- Lab PCs have no internet until the server is installed (they get DHCP + internet from the server). Install the lab PC packages **before** switching the adapter to `examnet`, or install the server first.
- USB test: install the VirtualBox Extension Pack, then on the lab PC VM use **Devices → USB → your pen drive**.


## One-file install (easiest)
`dist/examshield-1.0.0.run` contains the whole program. Copy **only this file** to every Linux machine
(server and lab PCs), then:
```bash
sudo bash examshield-1.0.0.run --role server --mode central --lab 504            # teacher server
sudo bash examshield-1.0.0.run --role client --server 10.10.10.1 --code 4829-13  # each lab PC
wget -nv -O- http://10.10.10.1/examshield/join.sh | sudo bash -s 4829-13      # each lab PC, no file needed
```
It checks its own SHA-256 checksum, unpacks to `/usr/local/src/examshield-1.0.0` (docs and tests stay
there, e.g. `tests/integration/run_matrix.sh`) and runs the normal installer. Without options it shows the
role menu. `bash examshield-1.0.0.run --extract <folder>` only unpacks.

## 2. Copy the project into the VMs
Copy `dist/examshield-1.0.0.tar.gz` (shared folder, USB, or `scp`), then:
```bash
tar xzf examshield-1.0.0.tar.gz && cd examshield-1.0.0
```

## 3. Install the TEACHER SERVER
Central mode (default, 2 network cards):
```bash
sudo ./examshield-install --role server --mode central --lab 504
```
It detects the internet card (default route) and the lab card (the other one) and asks you to confirm.
Non-interactive: `sudo ./examshield-install --role server --mode central --wan-nic enp0s3 --lab-nic enp0s8 --lab 504 --yes`

LAN mode (lab PCs already on the university network, **no DHCP**):
```bash
sudo ./examshield-install --role server --mode lan --lab 504
```
At the end it prints the **pairing code** and the lab PC command. Show it again any time: `sudo examctl pair-code`.

## 4. Install every LAB PC
Easiest: on the lab PC run the ONE line the server printed (the lab PC downloads ExamShield from the server):
```bash
wget -nv -O- http://10.10.10.1/examshield/join.sh | sudo bash -s 4829-13
```
Or, with a copy of the project on the lab PC:
```bash
sudo ./examshield-install --role client --server 10.10.10.1 --code 4829-13
```
(Use the server's real IP in LAN mode.) Without flags it asks; in central mode it suggests the default gateway.
Install as the lab admin user, **not** as `student`. A `student` user is created if missing (password `student`, change it).

## 5. Register the PCs on the server
```bash
sudo examctl discover        # or: sudo examctl add es-pc1 10.10.10.101
sudo examctl check
```

## 6. Use it
```bash
sudo examctl start --lab 504 --allow-preset demo-portal
sudo examctl status
sudo examctl stop
sudo examctl report
sudo examshield               # text menu
```

## Uninstall
```bash
sudo ./examshield-install --uninstall                 # keeps examadmin disabled
sudo ./examshield-install --uninstall --remove-users  # also deletes examadmin
```
Emergency on one lab PC: `sudo examshield-agent unlock`.
