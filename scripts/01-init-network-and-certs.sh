#!/usr/bin/env bash
set -e

docker network inspect vuln-lab-net >/dev/null 2>&1 || \
  docker network create --driver bridge --internal --subnet 172.28.0.0/24 vuln-lab-net

mkdir -p target/certs target/html/backup
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout target/certs/server.key \
  -out target/certs/server.crt \
  -subj "/CN=target-web.local"

echo "<h1>Internal Target Web App</h1>" > target/html/index.html
echo "DB_PASS=demo_exposed_backup_123" > target/html/backup/db_config.txt.bak
echo "[+] Init completed. Network vuln-lab-net is isolated."