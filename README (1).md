# 🦖 Pterodactyl 1-Click Installer

### MADE BY GUTSS_FF

Bas **Panel domain** aur **Wings domain** daalo. Panel, database, SSL, Wings, Location, Node aur game ports script khud set karti hai.

## 🚀 Install

```bash
git clone https://github.com/gutssffofficial-byte/Pterodactyl-installer.git
cd Pterodactyl-installer
chmod +x install.sh
sudo ./install.sh
```

Menu me **1) Full Install** choose karo.

## ✨ Features

- 1-Click Panel + Wings install
- Cloudflare Tunnel **ya** Let's Encrypt SSL
- Custom admin username, email aur password
- Node name aur location VPS ki IP location se (badal bhi sakte ho)
- Panel v1.x ya v2.x choose karo
- Blueprint, themes aur tools menu
- Auto Wings config aur ports `25565-25600`
- Sirf Panel / sirf Wings mode
- Update, Backup, Status, Restart, Uninstall

## 🎨 Blueprint / Themes / Tools (option 10)

- Blueprint sirf **Panel v1.x** par chalta hai.
- **Jishnu Tools** third-party script hai (`codes.jishnu.site`). Uska code yahan check nahi kiya ja sakta aur wo root par chalta hai, apne risk par use karo.

## ✅ Requirements

- Fresh **Ubuntu 22.04 / 24.04 / 26.04** ya **Debian 12 / 13**
- Root access, 2 alag domains (jaise `panel.example.com`, `node.example.com`)
- **KVM VPS best hai.** LXC me Proxmox host par ye chalana padega:
  `pct set <CTID> --features nesting=1,keyctl=1` (phir CT restart)

## 🌐 SSL ke 2 tarike

**A) Public IP hai:** dono domain ka A record server IP par lagao (grey cloud), token pucha jaye to ENTER dabao. Port `80, 443, 8080, 2022` open rakho.

**B) NAT / public IP nahi:** Cloudflare Zero Trust me tunnel banao, token paste karo. Script rukegi, tab Public Hostnames add karo:

| Hostname | Service |
|---|---|
| panel domain | `HTTP localhost:80` |
| wings domain | `HTTP localhost:8080` |

> ⚠️ Tunnel sirf Panel aur Wings (web) ke liye hai. Game ports aur SFTP (2022) ke liye public IP ya port forwarding chahiye.

**Alag server par Wings + Tunnel:** Panel me node ka Daemon Port `443` aur **Behind Proxy** ON rakho, phir menu option 3 chalao.

## 🔑 Login details

```bash
sudo cat /root/gutss-panel-info.txt
```

`/var/www/pterodactyl/.env` ka backup sambhal ke rakho (option 8).

## ⚙️ Optional

```bash
sudo TZ_NAME=Asia/Kolkata PORTS=25565-25700 ./install.sh
```

## 🛠️ Problem aaye to

```bash
tail -n 50 /var/log/gutss-installer.log
journalctl -u wings -n 50
journalctl -u pteroq -n 50
```

---

**MADE BY GUTSS_FF** · Pterodactyl® unke apne owners ka project hai; ye unofficial installer hai.
