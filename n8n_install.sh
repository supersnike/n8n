#!/bin/bash

#=============================================================================
# Установка n8n с Docker и Nginx, с гибким HTTP/HTTPS по IP и домену
# Версия: 1.2
#=============================================================================

set -euo pipefail

# Цвета
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'

# Пути
INSTALL_DIR="/opt/n8n"
LOG_FILE="/var/log/n8n-install.log"
ENV_FILE="${INSTALL_DIR}/.env"
VARS_FILE="${INSTALL_DIR}/install_vars.txt"

# Логирование: дублировать вывод в лог и на экран
exec > >(tee -a "$LOG_FILE") 2>&1

echo -e "${BLUE}=== Старт установки: $(date) ===${NC}"

# Проверка root
if [[ $EUID -ne 0 ]]; then
  echo -e "${RED}Скрипт нужен root. Запустите: sudo $0${NC}"
  exit 1
fi

# IP сервера
SERVER_IP=$(curl -s ifconfig.me || curl -s icanhazip.com || hostname -I | awk '{print $1}')
if [[ -z "${SERVER_IP}" ]]; then
  echo -e "${RED}Не удалось определить IP сервера${NC}"; exit 1
fi
echo -e "${GREEN}IP сервера: ${SERVER_IP}${NC}"

# Домен
read -p "Введите домен (Enter — если домена нет): " DOMAIN || true
USE_DOMAIN=false
if [[ -n "${DOMAIN:-}" ]]; then
  USE_DOMAIN=true
  echo -e "${GREEN}Домен: ${DOMAIN}${NC}"
else
  echo -e "${YELLOW}Домен не указан. Будет доступ только по IP.${NC}"
fi

# Этап 1: Обновление системы (показывать весь вывод)
echo -e "${BLUE}[Этап 1/10] Обновление системы (apt update/upgrade)${NC}"
export DEBIAN_FRONTEND=noninteractive
apt update
apt -y upgrade -o Dpkg::Options::='--force-confdef' -o Dpkg::Options::='--force-confold'

# Утилиты
echo -e "${BLUE}[Этап 2/10] Установка базовых пакетов${NC}"
apt install -y curl ca-certificates software-properties-common gnupg lsb-release ufw

# Этап 3: Docker
echo -e "${BLUE}[Этап 3/10] Установка Docker${NC}"
if ! command -v docker >/dev/null 2>&1; then
  install_distro=$(lsb_release -is 2>/dev/null || echo Ubuntu)
  curl -fsSL https://download.docker.com/linux/${install_distro,,}/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/${install_distro,,} $(lsb_release -cs) stable" \
    > /etc/apt/sources.list.d/docker.list
  apt update
  apt install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
  systemctl enable --now docker
else
  echo -e "${YELLOW}Docker уже установлен${NC}"
fi
docker --version || true
docker compose version || true

# Этап 4: Nginx
echo -e "${BLUE}[Этап 4/10] Установка и включение Nginx${NC}"
if ! command -v nginx >/dev/null 2>&1; then
  apt install -y nginx
  systemctl enable --now nginx
else
  echo -e "${YELLOW}Nginx уже установлен${NC}"
  systemctl enable --now nginx
fi
nginx -v 2>&1 || true

# Этап 5: Директории
echo -e "${BLUE}[Этап 5/10] Создание директорий${NC}"
mkdir -p "$INSTALL_DIR"

# Этап 6: Docker Compose файл (без version, с healthcheck)
echo -e "${BLUE}[Этап 6/10] Генерация docker-compose.yml${NC}"
cat > "${INSTALL_DIR}/docker-compose.yml" <<'YAML'
services:
  n8n:
    image: n8nio/n8n:latest
    container_name: n8n
    restart: unless-stopped
    ports:
      - "127.0.0.1:5678:5678"
    environment:
      - N8N_HOST=${N8N_HOST}
      - N8N_PORT=5678
      - N8N_PROTOCOL=${N8N_PROTOCOL}
      - N8N_SECURE_COOKIE=${N8N_SECURE_COOKIE}
      - NODE_ENV=production
      - WEBHOOK_URL=${WEBHOOK_URL}
      - GENERIC_TIMEZONE=${GENERIC_TIMEZONE}
      - DB_SQLITE_POOL_SIZE=${DB_SQLITE_POOL_SIZE:-3}
      - N8N_RUNNERS_ENABLED=${N8N_RUNNERS_ENABLED:-true}
      - N8N_BLOCK_ENV_ACCESS_IN_NODE=${N8N_BLOCK_ENV_ACCESS_IN_NODE:-false}
      - N8N_GIT_NODE_DISABLE_BARE_REPOS=${N8N_GIT_NODE_DISABLE_BARE_REPOS:-true}
      - N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS=${N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS:-true}
    volumes:
      - n8n_data:/home/node/.n8n
    user: "1000:1000"
    healthcheck:
      test: ["CMD-SHELL", "wget -qO- http://127.0.0.1:5678 || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 20
      start_period: 20s
volumes:
  n8n_data:
YAML

# Этап 7: .env с гибкой логикой secure cookie и URL
echo -e "${BLUE}[Этап 7/10] Создание .env${NC}"
# По умолчанию — HTTP, secure cookie off (включим позже если будет HTTPS)
N8N_HOST_VAL=$([[ "$USE_DOMAIN" == true ]] && echo "$DOMAIN" || echo "$SERVER_IP")
N8N_PROTOCOL_VAL="http"
WEBHOOK_URL_VAL="http://${N8N_HOST_VAL}/"
N8N_SECURE_COOKIE_VAL="false"

cat > "$ENV_FILE" <<EOF
N8N_HOST=${N8N_HOST_VAL}
N8N_PROTOCOL=${N8N_PROTOCOL_VAL}
WEBHOOK_URL=${WEBHOOK_URL_VAL}
GENERIC_TIMEZONE=Europe/Moscow
N8N_SECURE_COOKIE=${N8N_SECURE_COOKIE_VAL}
DB_SQLITE_POOL_SIZE=3
N8N_RUNNERS_ENABLED=true
N8N_BLOCK_ENV_ACCESS_IN_NODE=false
N8N_GIT_NODE_DISABLE_BARE_REPOS=true
N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS=true
EOF
echo -e "${GREEN}.env создан: ${ENV_FILE}${NC}"

# Этап 8: Начальная конфигурация Nginx — HTTP для IP и (если есть) домена
echo -e "${BLUE}[Этап 8/10] Генерация начальной конфигурации Nginx (HTTP)${NC}"
cat > /etc/nginx/sites-available/n8n-ip <<EOF
server {
    listen 80;
    server_name ${SERVER_IP};
    access_log /var/log/nginx/n8n_ip_access.log;
    error_log  /var/log/nginx/n8n_ip_error.log;

    location / {
        proxy_pass http://127.0.0.1:5678;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF

if [[ "$USE_DOMAIN" == true ]]; then
cat > /etc/nginx/sites-available/n8n-domain <<EOF
server {
    listen 80;
    server_name ${DOMAIN};
    access_log /var/log/nginx/n8n_domain_access.log;
    error_log  /var/log/nginx/n8n_domain_error.log;

    location / {
        proxy_pass http://127.0.0.1:5678;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF
fi

rm -f /etc/nginx/sites-enabled/default || true
ln -sf /etc/nginx/sites-available/n8n-ip /etc/nginx/sites-enabled/n8n-ip
if [[ "$USE_DOMAIN" == true ]]; then
  ln -sf /etc/nginx/sites-available/n8n-domain /etc/nginx/sites-enabled/n8n-domain
fi
nginx -t && systemctl reload nginx

# Этап 9: Запуск контейнера n8n
echo -e "${BLUE}[Этап 9/10] Запуск n8n контейнера${NC}"
cd "$INSTALL_DIR"
docker compose pull
docker compose up -d

echo "Ожидание готовности n8n (healthcheck)..."
for i in {1..60}; do
  status=$(docker inspect -f '{{.State.Health.Status}}' n8n 2>/dev/null || echo "starting")
  echo "  [$i/60] health: $status"
  [[ "$status" == "healthy" ]] && break
  sleep 2
done

# Этап 10: Попытка получить сертификат, если есть домен
HAS_CERT="false"
if [[ "$USE_DOMAIN" == true ]]; then
  echo -e "${BLUE}[Этап 10/10] Попытка выпустить сертификат для ${DOMAIN}${NC}"
  if ! command -v certbot >/dev/null 2>&1; then
    apt install -y certbot python3-certbot-nginx
  fi

  # Проверка, что домен указывает на наш IP
  DOMAIN_IP=$(getent ahostsv4 "$DOMAIN" | awk '/STREAM/ {print $1; exit}' || true)
  echo "DNS ${DOMAIN} -> ${DOMAIN_IP:-не разрешается}"
  if [[ -n "${DOMAIN_IP:-}" && "$DOMAIN_IP" == "$SERVER_IP" ]]; then
    set +e
    certbot --nginx -d "$DOMAIN" -n --agree-tos --register-unsafely-without-email --no-redirect
    rc=$?
    set -e
    if [[ $rc -eq 0 ]]; then
      echo -e "${GREEN}Сертификат получен для ${DOMAIN}${NC}"
      HAS_CERT="true"
    else
      echo -e "${YELLOW}Сертификат получить не удалось (код $rc). Продолжаем на HTTP.${NC}"
    fi
  else
    echo -e "${YELLOW}Домен не указывает на наш IP. Пропускаем SSL.${NC}"
  fi
fi

# Если сертификат получен — добавим HTTPS для домена и IP, сохраним HTTP также
if [[ "$HAS_CERT" == "true" ]]; then
  # Включить secure cookie и https в .env
  sed -i "s|^N8N_PROTOCOL=.*|N8N_PROTOCOL=https|g" "$ENV_FILE"
  sed -i "s|^WEBHOOK_URL=.*|WEBHOOK_URL=https://${N8N_HOST_VAL}/|g" "$ENV_FILE"
  sed -i "s|^N8N_SECURE_COOKIE=.*|N8N_SECURE_COOKIE=true|g" "$ENV_FILE"

  # HTTPS для домена (сертификат certbot уже подключил через include в server 443)
  # Добавим отдельный сервер для IP по HTTPS с самоподписанным? Не нужно.
  # Правильно: IP по HTTPS обычно без валидного сертификата. Но требование — доступ по IP и домену.
  # Поэтому: оставляем IP по HTTP (80), домен — по HTTPS (443) и HTTP (80).
  # Дополнительно: если нужен HTTPS на IP — можно сгенерировать self-signed, но это будет невалидно.

  # Перезапуск контейнера, чтобы применить secure cookie
  docker compose restart
else
  # Оставить только HTTP и secure cookie false
  sed -i "s|^N8N_PROTOCOL=.*|N8N_PROTOCOL=http|g" "$ENV_FILE"
  sed -i "s|^WEBHOOK_URL=.*|WEBHOOK_URL=http://${N8N_HOST_VAL}/|g" "$ENV_FILE"
  sed -i "s|^N8N_SECURE_COOKIE=.*|N8N_SECURE_COOKIE=false|g" "$ENV_FILE"
  docker compose restart
fi

# UFW (не обязательно, но полезно)
if command -v ufw >/dev/null 2>&1; then
  ufw allow 80/tcp || true
  ufw allow 443/tcp || true
fi

# Сохранение переменных
cat > "$VARS_FILE" <<EOF
# Дата установки: $(date)
SERVER_IP=${SERVER_IP}
DOMAIN=${DOMAIN:-}
USE_DOMAIN=${USE_DOMAIN}
HAS_CERT=${HAS_CERT}
INSTALL_DIR=${INSTALL_DIR}
LOG_FILE=${LOG_FILE}
ENV_FILE=${ENV_FILE}
EOF

echo ""
echo -e "${GREEN}=== Установка завершена ===${NC}"

# Сводка доступности
echo "Доступ к n8n:"
echo "  По IP:  http://${SERVER_IP}"
if [[ "$HAS_CERT" == "true" ]]; then
  if [[ "$USE_DOMAIN" == true ]]; then
    echo "  По домену (HTTP):  http://${DOMAIN}"
    echo "  По домену (HTTPS): https://${DOMAIN}"
  fi
  echo -e "${GREEN}Secure cookie включён, HTTPS активен для домена.${NC}"
else
  if [[ "$USE_DOMAIN" == true ]]; then
    echo "  По домену (HTTP):  http://${DOMAIN}"
    echo -e "${YELLOW}HTTPS недоступен (сертификат не выдан), secure cookie отключён.${NC}"
  fi
fi

echo ""
echo "Ключевые пути:"
echo "  ${INSTALL_DIR}"
echo "  ${ENV_FILE}"
echo "  ${LOG_FILE}"
echo "  ${VARS_FILE}"
echo ""
echo "Полезные команды:"
echo "  docker logs -f n8n"
echo "  cd ${INSTALL_DIR} && docker compose restart"
echo "  nginx -t && systemctl reload nginx"