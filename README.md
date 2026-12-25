# TechSolutions Ltd: Linux Network Infrastructure

A complete small-company network on one **Ubuntu Server 26.04** virtual machine: automatic addressing, names, website, shared files, email, security, monitoring and backups.

Built by **Meshack Kimaro**, Institute of Accountancy Arusha, Linux Administration (CSU07314).

## What you get

| Service | Software | What it does |
| --- | --- | --- |
| DHCP | Kea | Gives devices their addresses |
| DNS | BIND9 | Turns names into addresses |
| Web | Nginx + SSL | Company staff portal |
| Files | Samba | Shared folder |
| Mail | Postfix + Dovecot | Internal email |
| Security | UFW, Fail2ban, SSH keys, auditd, AIDE | Protects the server |
| Monitoring | Prometheus + Grafana | Shows server health |
| Backups | Bash + cron | Daily copies |

## Network

```
Internet -- VMware NAT -- [ens33  srv1  ens37] -- host-only network 192.168.10.0/24
                                                   |-- admin computer  .1
                                                   |-- clients (DHCP)  .100 - .200
```

`srv1` is `192.168.10.2`. The domain is `techsolutions.lan`.

## Repository

| Folder | Contents |
| --- | --- |
| `configs/` | Server configuration files |
| `scripts/` | Backup script |
| `website/` | Staff portal page |
| `docs/` | Report and presentation |
| `screenshots/` | Proof that the services work |

## Build it yourself

You need VMware Workstation and an Ubuntu Server 26.04 ISO. Give the server 2 CPUs, 4 GB RAM or more, and 35 GB of disk or more.

> Your network card names may differ. Run `ip -br link` and replace `ens33` (internet) and `ens37` (private) wherever they appear.

### 1. Network

1. Add two network adapters: **NAT** and **host-only**.
2. In VMware's Virtual Network Editor, set the host-only subnet to `192.168.10.0` and **turn off its DHCP**.
3. On the server:

```bash
sudo hostnamectl set-hostname srv1
sudo tee /etc/netplan/60-techlan.yaml > /dev/null <<'EOF'
network:
  version: 2
  ethernets:
    ens37:
      dhcp4: false
      addresses: [192.168.10.2/24]
EOF
sudo chmod 600 /etc/netplan/60-techlan.yaml
sudo netplan apply
```

### 2. Get the files and install

```bash
git clone https://github.com/YOUR_USERNAME/techsolutions-config.git
cd techsolutions-config
sudo apt update
sudo apt install bind9 bind9-dnsutils kea-dhcp4-server nginx samba postfix \
  dovecot-core dovecot-imapd fail2ban auditd aide aide-common unattended-upgrades \
  libpam-pwquality prometheus prometheus-node-exporter -y
```

When Postfix asks, choose **Internet Site** and enter `techsolutions.lan`.

### 3. Certificate and website

```bash
sudo openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
  -keyout /etc/ssl/private/techsolutions.key -out /etc/ssl/certs/techsolutions.crt \
  -subj "/CN=www.techsolutions.lan" \
  -addext "subjectAltName=DNS:www.techsolutions.lan,DNS:mail.techsolutions.lan"
sudo mkdir -p /var/www/techsolutions/admin
sudo cp website/index.html /var/www/techsolutions/
echo '<h1>Admin area</h1>' | sudo tee /var/www/techsolutions/admin/index.html
printf "admin:$(openssl passwd -apr1)\n" | sudo tee /etc/nginx/.htpasswd > /dev/null
```

### 4. Apply the configuration

```bash
C=configs/etc
sudo mkdir -p /etc/bind/zones /etc/security/pwquality.conf.d /srv/samba/shared
sudo cp $C/bind/named.conf.options $C/bind/named.conf.local /etc/bind/
sudo cp $C/bind/zones/* /etc/bind/zones/
sudo cp $C/kea/kea-dhcp4.conf /etc/kea/
sudo cp $C/nginx/sites-available/techsolutions /etc/nginx/sites-available/
sudo ln -sf /etc/nginx/sites-available/techsolutions /etc/nginx/sites-enabled/
sudo cp $C/samba/smb.conf /etc/samba/
sudo cp $C/postfix/main.cf $C/postfix/master.cf /etc/postfix/
sudo cp $C/dovecot/conf.d/99-local.conf /etc/dovecot/conf.d/
sudo cp $C/fail2ban/jail.local /etc/fail2ban/
sudo cp $C/security/pwquality.conf.d/ts.conf /etc/security/pwquality.conf.d/
sudo cp $C/audit/rules.d/ts.rules /etc/audit/rules.d/
sudo cp $C/apt/apt.conf.d/20auto-upgrades /etc/apt/apt.conf.d/
sudo cp $C/default/prometheus $C/default/prometheus-node-exporter /etc/default/
sudo augenrules --load
```

### 5. Users and shared folder

```bash
sudo groupadd -f staff
sudo useradd -m -s /usr/sbin/nologin -G staff amina
sudo passwd amina
sudo smbpasswd -a amina
sudo chgrp staff /srv/samba/shared
sudo chmod 2770 /srv/samba/shared
```

### 6. Monitoring

```bash
sudo mkdir -p /etc/apt/keyrings
sudo wget -O /etc/apt/keyrings/grafana.asc https://apt.grafana.com/gpg-full.key
echo "deb [signed-by=/etc/apt/keyrings/grafana.asc] https://apt.grafana.com stable main" | sudo tee /etc/apt/sources.list.d/grafana.list
sudo apt update && sudo apt install grafana -y
sudo systemctl enable --now grafana-server
```

Open `http://192.168.10.2:3000`, change the default password, add Prometheus (`http://127.0.0.1:9090`) as a data source and import dashboard `1860`.

### 7. Start services and backups

```bash
sudo systemctl restart named kea-dhcp4-server nginx smbd postfix dovecot fail2ban prometheus prometheus-node-exporter
sudo install -m 700 scripts/ts-backup.sh /usr/local/sbin/
echo '0 2 * * * root /usr/local/sbin/ts-backup.sh >> /var/log/ts-backup.log 2>&1' | sudo tee /etc/cron.d/ts-backup
sudo aideinit -y -f
```

### 8. Firewall

```bash
sudo ufw allow in on ens37 from 192.168.10.1 to any port 22,3000 proto tcp
sudo ufw allow in on ens37 to any port 53
sudo ufw allow in on ens37 to any port 67 proto udp
sudo ufw allow in on ens37 to any port 25,80,443,445,587,993 proto tcp
sudo sed -i 's|^#net/ipv4/ip_forward=1|net/ipv4/ip_forward=1|' /etc/ufw/sysctl.conf
sudo ufw route allow in on ens37 out on ens33
sudo tee -a /etc/ufw/before.rules > /dev/null <<'EOF'

*nat
:POSTROUTING ACCEPT [0:0]
-A POSTROUTING -s 192.168.10.0/24 -o ens33 -j MASQUERADE
COMMIT
EOF
sudo ufw enable
```

Run the `tee` command only once.

### 9. Secure SSH (do this last)

First, on your **admin computer**:

```bash
ssh-keygen -t ed25519          # do not overwrite an existing key
ssh-copy-id USER@192.168.10.2
ssh USER@192.168.10.2          # must log in with the key
```

Only then, on the **server**, inside the cloned folder:

```bash
sudo cp configs/etc/ssh/sshd_config.d/00-hardening.conf /etc/ssh/sshd_config.d/
sudo sshd -t && sudo systemctl restart ssh
```

## Check that it works

From the admin computer:

```bash
dig @192.168.10.2 www.techsolutions.lan +short
curl -k https://www.techsolutions.lan
smbclient //192.168.10.2/shared -U amina -c 'ls'
```

To test DHCP, connect a second VM to the host-only network. It should get an address from `.100` to `.200`.

## Troubleshooting

| Problem | Try |
| --- | --- |
| A service will not start | `systemctl status NAME` and `journalctl -u NAME -n 30` |
| Nginx fails | `sudo nginx -t` shows the file and line |
| Private adapter is down | Check it is **Connected** in VMware, then `sudo netplan apply` |
| Suddenly cannot connect | In the VM console: `sudo fail2ban-client unban --all` |
| Names do not resolve | Point your computer's DNS at `192.168.10.2` for `techsolutions.lan` |

## Limits

This is a learning lab: one server, a self-signed certificate, internal mail only, and backups on the same disk. Real use needs redundancy and off-site backups. Passwords and private keys are not stored in this repository.
