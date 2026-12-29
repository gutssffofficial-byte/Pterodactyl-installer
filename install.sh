#!/usr/bin/env bash
# ============================================================
#   MADE BY GUTSS_FF
#   1-Click Pterodactyl Panel + Wings Installer
#   Ubuntu 22.04/24.04/26.04 | Debian 12/13
# ============================================================
set -Eeuo pipefail

PANEL_DIR=/var/www/pterodactyl
LOG=/var/log/gutss-installer.log
INFO=/root/gutss-panel-info.txt
TZ_NAME="${TZ_NAME:-}"
PORTS="${PORTS:-25565-25600}"
PANEL="" WINGS="" CF_TOKEN="" PANEL_MAJOR=1
ADMIN_USER=admin ADMIN_EMAIL="" ADMIN_PASS="" NODE_NAME="" LOC_SHORT="" LOC_LONG=""
export DEBIAN_FRONTEND=noninteractive COMPOSER_ALLOW_SUPERUSER=1

R='\e[31m' G='\e[32m' Y='\e[33m' C='\e[36m' B='\e[1m' N='\e[0m'

ok()     { echo -e "${G}[OK]${N} $*"; }
warn()   { echo -e "${Y}[!]${N} $*"; }
die()    { echo -e "${R}[XX]${N} $*"; exit 1; }
ask()    { local a; read -rp "$(echo -e "${B}$1${N} ")" a; echo "$a"; }
yes_no() { [[ "$(ask "$1 (y/N):")" =~ ^[Yy]$ ]]; }

banner() {
  clear 2>/dev/null || true
  echo -e "${C}"
  cat <<'ART'
   ____ _   _ _____ ____ ____      _____ _____
  / ___| | | |_   _/ ___/ ___|    |  ___|  ___|
 | |  _| | | | | | \___ \___ \    | |_  | |_
 | |_| | |_| | | |  ___) |__) |   |  _| |  _|
  \____|\___/  |_| |____/____/____|_|   |_|
                            |_____|
ART
  echo -e "${N}${B}  MADE BY GUTSS_FF | Pterodactyl 1-Click Installer${N}\n"
}

# Spinner ke saath step chalao, output log me jata hai
step() {
  local msg="$1" i=0 s='|/-\' pid; shift
  ( set -e; "$@" ) >>"$LOG" 2>&1 &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    printf '\r [%s] %s' "${s:i++%4:1}" "$msg"; sleep 0.2
  done
  if wait "$pid"; then
    printf '\r %b %s\n' "${G}[OK]${N}" "$msg"
  else
    printf '\r %b %s\n' "${R}[XX]${N}" "$msg"
    tail -n 20 "$LOG"
    die "Error. Poora log: $LOG"
  fi
}

apt_get() { apt-get -o DPkg::Lock::Timeout=300 -y "$@"; }

preflight() {
  [[ $EUID -eq 0 ]] || die "Root se chalao: sudo ./install.sh"
  command -v systemctl >/dev/null || die "systemd wala server chahiye."
  . /etc/os-release
  OS=$ID VER=${VERSION_ID:-} CODE=${VERSION_CODENAME:-}
  case "$OS $VER" in
    "ubuntu 22.04"|"ubuntu 24.04"|"ubuntu 26.04"|"debian 12"|"debian 13") ;;
    *) die "Supported nahi: $OS $VER" ;;
  esac
  case "$(uname -m)" in
    x86_64) ARCH=amd64 ;;
    aarch64) ARCH=arm64 ;;
    *) die "CPU supported nahi: $(uname -m)" ;;
  esac
  touch "$LOG"; chmod 600 "$LOG"
  command -v curl >/dev/null || { apt_get update && apt_get install curl; }
}

check_virt() {
  local v; v=$(systemd-detect-virt 2>/dev/null || true)
  if [[ $v == lxc || $v == openvz ]]; then
    warn "Ye '$v' container hai. Wings (Docker) yahan shayad na chale."
    warn "Proxmox host par: pct set <CTID> --features nesting=1,keyctl=1 phir CT restart."
    yes_no "Fir bhi continue?" || exit 0
  fi
}

# ---------------- Inputs ----------------
ask_domain() {
  local d
  while true; do
    d=$(ask "$1"); d=${d#*://}; d=${d%%/*}; d=${d,,}
    [[ $d =~ ^[a-z0-9-]+(\.[a-z0-9-]+)+$ ]] && { echo "$d"; return; }
    warn "Sahi domain daalo, jaise panel.example.com" >&2
  done
}

ask_token() {
  echo "Cloudflare Tunnel chahiye to token paste karo."
  echo "Public IP hai (direct SSL) to sirf ENTER dabao."
  read -rsp "Token: " CF_TOKEN; echo
  CF_TOKEN=${CF_TOKEN##* }
}

check_dns() {
  [[ -n $CF_TOKEN ]] && return 0
  local ip d
  ip=$(curl -4 -fsS --max-time 10 https://api.ipify.org || true)
  for d in "$@"; do
    if ! getent ahostsv4 "$d" | grep -q "^$ip "; then
      warn "$d is server ($ip) par point nahi kar raha. Cloudflare me grey cloud rakho."
      yes_no "Continue?" || exit 0
    fi
  done
}

ask_version() {
  echo "Panel version:"
  echo "  1) v1.x  - Blueprint + themes chalte hain [default]"
  echo "  2) v2.x  - naya panel, Blueprint NAHI chalta"
  if [[ "$(ask "Choose [1]:")" == 2 ]]; then PANEL_MAJOR=2; else PANEL_MAJOR=1; fi
}

ask_admin() {
  local u e p p2
  while true; do
    u=$(ask "Admin username [admin]:"); u=${u:-admin}; u=${u,,}
    [[ $u =~ ^[a-z0-9]([a-z0-9_.-]*[a-z0-9])?$ ]] && break
    warn "Sirf a-z 0-9 _ . - (shuru/end me letter ya number)"
  done
  while true; do
    e=$(ask "Admin email [admin@$PANEL]:"); e=${e:-admin@$PANEL}
    [[ $e =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] && break
    warn "Sahi email daalo"
  done
  while true; do
    read -rsp "Password (ENTER = auto): " p; echo
    [[ -z $p ]] && break
    if (( ${#p} >= 8 )) && [[ $p =~ [[:upper:]] && $p =~ [[:lower:]] && $p =~ [[:digit:]] ]]; then
      read -rsp "Password dobara: " p2; echo
      [[ $p == "$p2" ]] && break
      warn "Match nahi hua"
    else
      warn "8+ characters, 1 capital, 1 small, 1 number chahiye"
    fi
  done
  ADMIN_USER=$u ADMIN_EMAIL=$e ADMIN_PASS=$p
}

json_get() { sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" | head -n1; }

# VPS ki IP location se node name, location aur timezone
detect_location() {
  local j city cc tz
  j=$(curl -4 -fsS --max-time 10 https://ipinfo.io/json || true)
  city=$(json_get city <<<"$j" | tr -cd 'A-Za-z0-9 -' | tr ' ' '-')
  cc=$(json_get country <<<"$j" | tr -cd 'A-Za-z')
  tz=$(json_get timezone <<<"$j" | tr -cd 'A-Za-z0-9_/+-')
  city=${city:-Home}; cc=${cc:-XX}
  NODE_NAME="$city-$cc-Node"
  LOC_SHORT="${cc,,}-${city,,}"
  LOC_LONG="$city, $cc"
  TZ_NAME=${TZ_NAME:-${tz:-Asia/Kolkata}}
}

ask_node() {
  local n
  detect_location
  n=$(ask "Node name [$NODE_NAME]:" | tr -cd 'A-Za-z0-9 _.-')
  NODE_NAME=${n:-$NODE_NAME}
}

# Chune hue major version ka sabse naya stable tag
latest_tag() {
  local tag fallback=v1.15.3
  [[ $PANEL_MAJOR == 2 ]] && fallback=v2.0.0
  tag=$(curl -fsS --max-time 15 "https://api.github.com/repos/pterodactyl/panel/releases?per_page=50" \
    | grep -oE "\"tag_name\": *\"v$PANEL_MAJOR\.[0-9]+\.[0-9]+\"" | head -n1 | cut -d'"' -f4 || true)
  echo "${tag:-$fallback}"
}

panel_version() { sed -n "s/.*'version' => '\([^']*\)'.*/\1/p" "$PANEL_DIR/config/app.php" 2>/dev/null | head -n1; }

# ---------------- Panel ----------------
add_repos() {
  apt_get update
  apt_get install ca-certificates curl gnupg lsb-release
  if [[ $OS == ubuntu && $VER != 24.04 ]]; then
    apt_get install software-properties-common
    add-apt-repository -y ppa:ondrej/php
  elif [[ $OS == debian ]]; then
    curl -fsSLo /usr/share/keyrings/sury-php.gpg https://packages.sury.org/php/apt.gpg
    echo "deb [signed-by=/usr/share/keyrings/sury-php.gpg] https://packages.sury.org/php/ $CODE main" >/etc/apt/sources.list.d/sury-php.list
    if [[ $VER == 12 ]]; then
      curl -fsSL https://r.mariadb.com/downloads/mariadb_repo_setup | bash
      curl -fsSL https://packages.redis.io/gpg | gpg --dearmor --yes -o /usr/share/keyrings/redis.gpg
      echo "deb [signed-by=/usr/share/keyrings/redis.gpg] https://packages.redis.io/deb $CODE main" >/etc/apt/sources.list.d/redis.list
    fi
  fi
  apt_get update
}

install_deps() {
  apt_get install php8.3-{common,cli,gd,mysql,mbstring,bcmath,xml,fpm,curl,zip,intl} \
    mariadb-server redis-server nginx tar unzip git cron openssl
  curl -fsSL https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
  systemctl enable --now mariadb redis-server php8.3-fpm nginx cron
}

download_panel() {
  mkdir -p "$PANEL_DIR"; cd "$PANEL_DIR"
  curl -fsSL -o panel.tar.gz "https://github.com/pterodactyl/panel/releases/download/$(latest_tag)/panel.tar.gz"
  tar -xzf panel.tar.gz; rm panel.tar.gz
  chmod -R 755 storage/* bootstrap/cache/
  [[ -f .env ]] || cp .env.example .env
  composer install --no-dev --optimize-autoloader --no-interaction
  grep -q '^APP_KEY=base64:' .env || php artisan key:generate --force
}

setup_db() {
  mariadb <<SQL
CREATE USER IF NOT EXISTS 'pterodactyl'@'127.0.0.1' IDENTIFIED BY '$DB_PASS';
ALTER USER 'pterodactyl'@'127.0.0.1' IDENTIFIED BY '$DB_PASS';
CREATE DATABASE IF NOT EXISTS panel;
GRANT ALL PRIVILEGES ON panel.* TO 'pterodactyl'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL
}

# Sirf wahi options bhejta hai jo is panel version me maujood hain
art() {
  local cmd="$1" help a args=(); shift
  help=$(php artisan help "$cmd")
  for a in "$@"; do
    if grep -qE -- "--${a%%=*}([^a-zA-Z0-9-]|$)" <<<"$help"; then args+=("--$a"); fi
  done
  php artisan "$cmd" "${args[@]}" --no-interaction
}

set_env() {
  if grep -q "^$1=" .env; then sed -i "s|^$1=.*|$1=$2|" .env; else echo "$1=$2" >>.env; fi
}

configure_panel() {
  cd "$PANEL_DIR"
  art p:environment:setup author="$ADMIN_EMAIL" url="https://$PANEL" timezone="${TZ_NAME:-Asia/Kolkata}" \
    cache=redis session=redis queue=redis redis-host=127.0.0.1 redis-pass=null redis-port=6379 \
    settings-ui=true telemetry=false
  art p:environment:database host=127.0.0.1 port=3306 database=panel username=pterodactyl password="$DB_PASS"
  set_env APP_URL "https://$PANEL"
  if [[ -n $CF_TOKEN ]]; then set_env TRUSTED_PROXIES 127.0.0.1; fi
  php artisan config:clear
  php artisan migrate --seed --force
  chown -R www-data:www-data "$PANEL_DIR"
}

panel_services() {
  echo "* * * * * root php $PANEL_DIR/artisan schedule:run >> /dev/null 2>&1" >/etc/cron.d/pterodactyl
  cat >/etc/systemd/system/pteroq.service <<EOF
[Unit]
Description=Pterodactyl Queue Worker
After=redis-server.service

[Service]
User=www-data
Group=www-data
Restart=always
ExecStart=/usr/bin/php $PANEL_DIR/artisan queue:work --queue=high,standard,low --sleep=3 --tries=3
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable --now pteroq
}

get_ssl() {
  apt_get install certbot
  systemctl stop nginx 2>/dev/null || true
  certbot certonly --standalone -n --agree-tos --register-unsafely-without-email --keep-until-expiring \
    -d "$1" --pre-hook "systemctl stop nginx || true" \
    --post-hook "systemctl start nginx || true; systemctl try-restart wings || true"
  systemctl start nginx 2>/dev/null || true
}

setup_nginx() {
  local conf=/etc/nginx/sites-available/pterodactyl.conf top extra=""
  if [[ -n $CF_TOKEN ]]; then
    top="    listen 80;
    server_name $PANEL;"
    extra="        fastcgi_param HTTPS on;"
  else
    top="    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name $PANEL;
    ssl_certificate /etc/letsencrypt/live/$PANEL/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/$PANEL/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;"
  fi
  {
    if [[ -z $CF_TOKEN ]]; then
      printf 'server {\n    listen 80;\n    listen [::]:80;\n    server_name %s;\n    return 301 https://$server_name$request_uri;\n}\n' "$PANEL"
    fi
    cat <<EOF
server {
$top
    root $PANEL_DIR/public;
    index index.php;
    client_max_body_size 100m;
    client_body_timeout 120s;
    sendfile off;
    add_header X-Content-Type-Options nosniff;
    add_header X-Frame-Options DENY;
    add_header Referrer-Policy same-origin;
    add_header Content-Security-Policy "frame-ancestors 'self'";

    location / { try_files \$uri \$uri/ /index.php?\$query_string; }
    location ^~ /assets/ { try_files \$uri =404; }

    location ~ \.php\$ {
        fastcgi_split_path_info ^(.+\.php)(/.+)\$;
        fastcgi_pass unix:/run/php/php8.3-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param PHP_VALUE "upload_max_filesize = 100M \n post_max_size=100M";
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        fastcgi_param HTTP_PROXY "";
$extra
        fastcgi_buffer_size 16k;
        fastcgi_buffers 4 16k;
        fastcgi_read_timeout 300;
    }

    location ~ /\.ht { deny all; }
}
EOF
  } >"$conf"
  rm -f /etc/nginx/sites-enabled/default
  ln -sf "$conf" /etc/nginx/sites-enabled/pterodactyl.conf
  nginx -t
  systemctl restart nginx
}

create_admin() {
  cd "$PANEL_DIR"
  local a=(--email="$ADMIN_EMAIL" --username="$ADMIN_USER" --name-first=Admin --name-last=User --admin=1)
  if php artisan help p:user:make | grep -q -- '--password'; then
    php artisan p:user:make "${a[@]}" --password="$ADMIN_PASS" --no-interaction
  else
    printf '%s\n' "$ADMIN_PASS" | php artisan p:user:make "${a[@]}"
  fi
}

panel_install() {
  if [[ -f $INFO ]]; then warn "Panel pehle se installed hai (update ke liye option 4)."; return 0; fi
  step "Repositories add ho rahi hain" add_repos
  step "PHP, MariaDB, Redis, Nginx install" install_deps
  DB_PASS=$(openssl rand -hex 16)
  ADMIN_PASS=${ADMIN_PASS:-"Gf$(openssl rand -hex 6)9A"}
  step "Panel download + composer" download_panel
  step "Database setup" setup_db
  step "Panel configure + migrate" configure_panel
  step "Queue worker + cron" panel_services
  if [[ -z $CF_TOKEN ]]; then step "Panel SSL certificate" get_ssl "$PANEL"; fi
  step "Nginx setup" setup_nginx
  if ! create_admin >>"$LOG" 2>&1; then
    warn "Auto admin nahi bana, khud details bharo:"
    (cd "$PANEL_DIR" && php artisan p:user:make) || warn "Baad me option 5 use karo."
    ADMIN_PASS="(jo aapne type kiya)"
  fi
  cat >"$INFO" <<EOF
MADE BY GUTSS_FF
Panel    : https://$PANEL
Username : $ADMIN_USER
Email    : $ADMIN_EMAIL
Password : $ADMIN_PASS
DB Pass  : $DB_PASS
EOF
  chmod 600 "$INFO"
}

# ---------------- Cloudflare ----------------
install_cloudflared() {
  if ! command -v cloudflared >/dev/null; then
    curl -fsSL -o /tmp/cf.deb "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$ARCH.deb"
    dpkg -i /tmp/cf.deb
  fi
  if [[ -f /etc/systemd/system/cloudflared.service ]]; then
    echo "cloudflared service pehle se hai, restart kar rahe hain"
    systemctl restart cloudflared
  else
    cloudflared service install "$CF_TOKEN"
  fi
}

tunnel_setup() {
  [[ -n $CF_TOKEN ]] || return 0
  step "Cloudflare Tunnel" install_cloudflared
  echo -e "\n${Y}Cloudflare > Tunnel > Public Hostnames me add karo:${N}"
  if [[ -n $PANEL ]]; then echo "  $PANEL  ->  HTTP  localhost:80"; fi
  if [[ -n $WINGS ]]; then echo "  $WINGS  ->  HTTP  localhost:8080"; fi
  read -rp "Add karne ke baad ENTER dabao..."
}

# ---------------- Wings ----------------
install_wings_bin() {
  command -v docker >/dev/null || curl -fsSL https://get.docker.com | CHANNEL=stable bash
  systemctl enable --now docker
  mkdir -p /etc/pterodactyl
  curl -fsSL -o /usr/local/bin/wings.new "https://github.com/pterodactyl/wings/releases/latest/download/wings_linux_$ARCH"
  chmod 755 /usr/local/bin/wings.new
  mv /usr/local/bin/wings.new /usr/local/bin/wings
  cat >/etc/systemd/system/wings.service <<EOF
[Unit]
Description=Pterodactyl Wings Daemon
After=docker.service
Requires=docker.service
PartOf=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096
PIDFile=/var/run/wings/daemon.pid
ExecStart=/usr/local/bin/wings
Restart=on-failure
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
}

db() { mariadb -N panel -e "$1"; }

add_ports() {
  [[ $2 =~ ^([0-9]+)-([0-9]+)$ ]] || { echo "Range aise do: 25565-25600"; return 1; }
  local s=${BASH_REMATCH[1]} e=${BASH_REMATCH[2]} ip p rows=""
  (( s >= 1024 && e <= 65535 && s <= e && e - s < 1000 )) || { echo "Galat range"; return 1; }
  ip=$(hostname -I | awk '{print $1}')
  for ((p=s; p<=e; p++)); do rows+="($1,'$ip',$p,NOW(),NOW()),"; done
  db "INSERT IGNORE INTO allocations (node_id,ip,port,created_at,updated_at) VALUES ${rows%,}"
}

create_node() {
  cd "$PANEL_DIR"
  local loc mem disk port=8080 proxy=0
  if [[ -n $CF_TOKEN ]]; then port=443 proxy=1; fi
  loc=$(db "SELECT id FROM locations WHERE short='$LOC_SHORT' LIMIT 1")
  if [[ -z $loc ]]; then
    php artisan p:location:make --short="$LOC_SHORT" --long="$LOC_LONG" --no-interaction >>"$LOG" 2>&1
    loc=$(db "SELECT id FROM locations WHERE short='$LOC_SHORT' LIMIT 1")
  fi
  NODE_ID=$(db "SELECT id FROM nodes WHERE fqdn='$WINGS' LIMIT 1")
  if [[ -z $NODE_ID ]]; then
    mem=$(( $(free -m | awk '/^Mem:/{print $2}') - 1024 ))
    disk=$(( $(df -BM --output=avail / | tail -1 | tr -dc 0-9) - 5120 ))
    if (( mem < 512 )); then mem=512; fi
    if (( disk < 2048 )); then disk=2048; fi
    if ! art p:node:make name="$NODE_NAME" description="Made by GUTSS_FF" locationId="$loc" \
        fqdn="$WINGS" public=1 scheme=https proxy=$proxy maintenance=0 maxMemory=$mem \
        overallocateMemory=0 maxDisk=$disk overallocateDisk=0 uploadSize=100 \
        daemonListeningPort=$port daemonSFTPPort=2022 daemonBase=/var/lib/pterodactyl/volumes >>"$LOG" 2>&1
    then
      warn "Auto node nahi bana. Sawaal bharo: FQDN=$WINGS, port=$port, behind proxy=$proxy"
      php artisan p:node:make
    fi
    NODE_ID=$(db "SELECT id FROM nodes WHERE fqdn='$WINGS' LIMIT 1")
  fi
  [[ -n $NODE_ID ]] || die "Node nahi bana. Log: $LOG"
}

# Tunnel mode: bahar 443, server ke andar Wings 8080 par
tunnel_fix_wings() {
  [[ -n $CF_TOKEN ]] || return 0
  sed -i -E 's/^([[:space:]]+port:) 443$/\1 8080/' /etc/pterodactyl/config.yml
  echo "ignore_panel_config_updates: true" >>/etc/pterodactyl/config.yml
}

configure_wings() {
  cd "$PANEL_DIR"
  php artisan p:node:configuration "$NODE_ID" >/etc/pterodactyl/config.yml
  tunnel_fix_wings
  chmod 600 /etc/pterodactyl/config.yml
}

start_wings() {
  systemctl enable wings >>"$LOG" 2>&1
  systemctl restart wings
  sleep 5
  if systemctl is-active --quiet wings; then ok "Wings chal raha hai"
  else warn "Wings start nahi hua: journalctl -u wings -n 50"; fi
}

wings_local() {
  step "Docker + Wings install" install_wings_bin
  if [[ -z $CF_TOKEN ]]; then step "Wings SSL certificate" get_ssl "$WINGS"; fi
  create_node
  step "Wings auto configure" configure_wings
  add_ports "$NODE_ID" "$PORTS" >>"$LOG" 2>&1 || warn "Ports option 6 se add karo."
  start_wings
}

wings_remote() {
  check_virt
  WINGS=$(ask_domain "Wings domain:")
  ask_token
  check_dns "$WINGS"
  echo "Panel > Admin > Nodes > node > Configuration > Generate Token"
  echo "Jo command mile wo yahan paste karo:"
  local cmd url token id
  read -r cmd
  [[ $cmd =~ --panel-url[[:space:]]+([^[:space:]]+) ]] || die "panel-url nahi mila"
  url=${BASH_REMATCH[1]}
  [[ $cmd =~ --token[[:space:]]+([^[:space:]]+) ]] || die "token nahi mila"
  token=${BASH_REMATCH[1]}
  [[ $cmd =~ --node[[:space:]]+([0-9]+) ]] || die "node id nahi mila"
  id=${BASH_REMATCH[1]}
  step "Docker + Wings install" install_wings_bin
  tunnel_setup
  if [[ -z $CF_TOKEN ]]; then step "Wings SSL certificate" get_ssl "$WINGS"; fi
  (cd /etc/pterodactyl && wings configure --panel-url "$url" --token "$token" --node "$id" --override)
  tunnel_fix_wings
  start_wings
}

# ---------------- Menu actions ----------------
finish() {
  echo -e "\n${G}${B}=== INSTALL COMPLETE | MADE BY GUTSS_FF ===${N}"
  cat "$INFO"
}

full_install() {
  check_virt
  PANEL=$(ask_domain "Panel domain:")
  WINGS=$(ask_domain "Wings domain:")
  [[ $PANEL != "$WINGS" ]] || die "Dono domain alag hone chahiye."
  ask_token
  check_dns "$PANEL" "$WINGS"
  if [[ ! -f $INFO ]]; then ask_version; ask_admin; fi
  ask_node
  panel_install
  tunnel_setup
  wings_local
  finish
}

panel_only() {
  WINGS=""
  PANEL=$(ask_domain "Panel domain:")
  ask_token
  check_dns "$PANEL"
  if [[ ! -f $INFO ]]; then ask_version; ask_admin; fi
  detect_location
  panel_install
  tunnel_setup
  finish
}

has_panel() { [[ -f $PANEL_DIR/artisan ]] || { warn "Is server par panel nahi mila."; return 1; }; }

backup() {
  has_panel || return 0
  local d; d=/root/gutss-backups/$(date +%F_%H%M%S)
  mkdir -p "$d"; chmod 700 /root/gutss-backups
  mariadb-dump panel >"$d/panel.sql"
  cp "$PANEL_DIR/.env" "$d/"
  ok "Backup: $d"
}

update_all() {
  if [[ -f $PANEL_DIR/artisan ]]; then
    local cur tag
    cur=$(panel_version)
    [[ $cur =~ ^[12]\. ]] || { warn "Panel version pata nahi chala, update roka."; return 0; }
    PANEL_MAJOR=${cur%%.*}
    tag=$(latest_tag)
    backup
    (cd "$PANEL_DIR" && php artisan p:upgrade --release="${tag#v}")
    chown -R www-data:www-data "$PANEL_DIR"
    systemctl restart pteroq
    if [[ -f $PANEL_DIR/.blueprintrc ]]; then warn "Update ke baad Blueprint/theme dobara lagane pad sakte hain."; fi
  fi
  if command -v wings >/dev/null; then
    step "Wings update" install_wings_bin
    systemctl restart wings
  fi
  ok "Update ho gaya"
}

# ---------------- Blueprint / Themes / Tools ----------------
node_deps() {
  apt_get install ca-certificates curl git gnupg unzip wget zip
  mkdir -p /etc/apt/keyrings
  curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg
  echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" >/etc/apt/sources.list.d/nodesource.list
  apt_get update
  apt_get install nodejs
  npm i -g yarn
}

blueprint_files() {
  cd "$PANEL_DIR"
  curl -fsSL -o release.zip https://github.com/BlueprintFramework/framework/releases/latest/download/release.zip
  unzip -o release.zip
  yarn install
  printf 'WEBUSER="www-data";\nOWNERSHIP="www-data:www-data";\nUSERSHELL="/bin/bash";\n' >.blueprintrc
  chmod +x blueprint.sh
}

install_blueprint() {
  has_panel || return 0
  [[ $(panel_version) == 1.* ]] || { warn "Blueprint sirf Panel 1.x par chalta hai."; return 0; }
  backup
  step "Node.js 22 + Yarn" node_deps
  step "Blueprint download + yarn install" blueprint_files
  (cd "$PANEL_DIR" && bash blueprint.sh) || warn "Blueprint error, upar ka message dekho."
}

install_theme() {
  command -v blueprint >/dev/null || { warn "Pehle Blueprint install karo."; return 0; }
  local src name
  src=$(ask ".blueprint file ka URL ya path:")
  name=${src%%\?*}; name=${name##*/}
  [[ $name =~ ^[A-Za-z0-9_-]+\.blueprint$ ]] || { warn "File .blueprint honi chahiye"; return 0; }
  if [[ $src == https://* ]]; then
    curl -fsSL -o "$PANEL_DIR/$name" "$src" || { warn "Download fail"; return 0; }
  else
    cp "$src" "$PANEL_DIR/$name" || { warn "File nahi mili"; return 0; }
  fi
  backup
  (cd "$PANEL_DIR" && blueprint -install "${name%.blueprint}") || warn "Install fail"
}

jishnu_tools() {
  warn "Ye THIRD-PARTY script hai (codes.jishnu.site), is installer ka hissa nahi."
  warn "Iska asli code password ke peeche hai, check nahi ho sakta, aur root par chalta hai."
  [[ "$(ask "Apne risk par chalana ho to YES likho:")" == YES ]] || return 0
  if [[ -f $PANEL_DIR/artisan ]]; then backup; fi
  bash <(curl -fsSL https://codes.jishnu.site) || warn "Script error ke saath band hui"
}

addons_menu() {
  echo "  1) Blueprint install (official)"
  echo "  2) Theme / Extension install (.blueprint)"
  echo "  3) Jishnu Tools: blueprint, theme, tools (third-party)"
  echo "  0) Back"
  case "$(ask "Option:")" in
    1) install_blueprint ;;
    2) install_theme ;;
    3) jishnu_tools ;;
    *) return 0 ;;
  esac
}

new_admin() { has_panel || return 0; (cd "$PANEL_DIR" && php artisan p:user:make) || warn "User nahi bana"; }

ports_menu() {
  has_panel || return 0
  echo "ID  Name  Domain"
  db "SELECT id,name,fqdn FROM nodes"
  local id range
  id=$(ask "Node ID:")
  [[ $id =~ ^[0-9]+$ ]] || { warn "Galat ID"; return 0; }
  range=$(ask "Port range (25565-25600):")
  if add_ports "$id" "$range"; then ok "Ports add ho gaye"; else warn "Ports add nahi hue"; fi
}

status() {
  local s
  for s in nginx php8.3-fpm mariadb redis-server pteroq docker wings cloudflared; do
    if systemctl is-active --quiet "$s"; then ok "$s"; else warn "$s band / installed nahi"; fi
  done
  echo "Login details: $INFO"
}

restart_all() {
  local s
  for s in php8.3-fpm nginx mariadb redis-server pteroq docker wings cloudflared; do
    systemctl try-restart "$s" 2>/dev/null || true
  done
  ok "Services restart ho gayi"
}

uninstall() {
  [[ "$(ask "Sab delete hoga. Confirm ke liye DELETE likho:")" == DELETE ]] || return 0
  backup
  local s
  for s in wings pteroq; do systemctl disable --now "$s" 2>/dev/null || true; done
  rm -rf "$PANEL_DIR" /etc/pterodactyl /usr/local/bin/wings
  rm -f /etc/systemd/system/{pteroq,wings}.service /etc/cron.d/pterodactyl \
    /etc/nginx/sites-{enabled,available}/pterodactyl.conf "$INFO"
  if command -v mariadb >/dev/null; then
    mariadb -e "DROP DATABASE IF EXISTS panel; DROP USER IF EXISTS 'pterodactyl'@'127.0.0.1';"
  fi
  systemctl daemon-reload
  systemctl try-restart nginx 2>/dev/null || true
  ok "Uninstall done. Game files (/var/lib/pterodactyl) aur backups safe hain."
}

main() {
  preflight
  while true; do
    banner
    cat <<'MENU'
   1) Full Install (Panel + Wings)  [1-Click]
   2) Sirf Panel
   3) Sirf Wings (alag server)
   4) Update Panel + Wings
   5) Naya User / Admin banao
   6) Game Ports add karo
   7) Status check
   8) Backup
   9) Restart services
  10) Blueprint / Themes / Tools
  11) Uninstall
   0) Exit
MENU
    case "$(ask "Option:")" in
      1) full_install ;;
      2) panel_only ;;
      3) wings_remote ;;
      4) update_all ;;
      5) new_admin ;;
      6) ports_menu ;;
      7) status ;;
      8) backup ;;
      9) restart_all ;;
      10) addons_menu ;;
      11) uninstall ;;
      0) echo "Bye! MADE BY GUTSS_FF"; exit 0 ;;
      *) warn "Galat option" ;;
    esac
    read -rp "ENTER dabao..."
  done
}

main "$@"
