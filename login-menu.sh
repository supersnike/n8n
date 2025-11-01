#!/usr/bin/env bash
# Интерактивное меню для управления n8n
[[ -t 1 ]] || exit 0
set -euo pipefail

BASE_DIR="/opt/n8n"

pause() { read -n1 -rp $'\n[Enter] Вернуться в меню'; }
confirm() {
  read -rp "$1 [y/N]: " ans
  [[ "${ans:-N}" == [yY] ]] || { echo "Отменено."; return 1; }
}

install_n8n() {
  clear
  echo "[УСТАНОВКА] git clone и запуск установщика..."
  if [[ -d "$HOME/n8n" ]]; then
    echo "Каталог $HOME/n8n уже существует. Пропускаю git clone."
  else
    git clone https://github.com/supersnike/n8n.git "$HOME/n8n"
  fi
  bash "$HOME/n8n/n8n_install.sh"
  pause
}

logs_n8n() {
  clear
  echo "[ЛОГИ] docker logs -f n8n (Ctrl+C чтобы выйти)"
  echo
  docker logs -f n8n || true
  pause
}

stop_n8n() {
  clear
  echo "[ОСТАНОВКА] cd $BASE_DIR && docker compose down"
  confirm "Остановить n8n?" || return
  cd "$BASE_DIR" && docker compose down
  pause
}

start_n8n() {
  clear
  echo "[ЗАПУСК] cd $BASE_DIR && docker compose up -d"
  confirm "Запустить n8n?" || return
  cd "$BASE_DIR" && docker compose up -d
  pause
}

restart_n8n() {
  clear
  echo "[ПЕРЕЗАПУСК] cd $BASE_DIR && docker compose restart"
  confirm "Перезапустить n8n?" || return
  cd "$BASE_DIR" && docker compose restart
  pause
}

update_n8n() {
  clear
  cat <<CMD
[ОБНОВЛЕНИЕ]
cd $BASE_DIR && docker compose pull && docker compose down && docker compose up -d
CMD
  confirm "Обновить n8n до свежих образов?" || return
  cd "$BASE_DIR" && docker compose pull && docker compose down && docker compose up -d
  pause
}

backup_n8n() {
  clear
  echo "[РЕЗЕРВНАЯ КОПИЯ] n8n_data -> /root/n8n-backup-YYYYMMDD.tar.gz"
  confirm "Сделать бэкап сейчас?" || return
  docker run --rm -v n8n_data:/data -v /root:/backup alpine \
    tar czf "/backup/n8n-backup-$(date +%Y%m%d).tar.gz" -C /data .
  ls -lh /root/n8n-backup-*.tar.gz | tail -n 1
  pause
}

while true; do
  clear
  cat <<MENU
╔════════════════════════════════════════╗
║            Меню управления n8n         ║
╠════════════════════════════════════════╣
║ 1) Установка n8n (git clone + install) ║
║ 2) Просмотр логов (docker logs -f n8n) ║
║ 3) Остановка n8n                       ║
║ 4) Запуск n8n                          ║
║ 5) Перезапуск n8n                      ║
║ 6) Обновление n8n                      ║
║ 7) Резервное копирование               ║
║ 8) Перейти в обычный shell             ║
║ 0) Выйти из сессии                     ║
╚════════════════════════════════════════╝
MENU
  read -rp "Выбор: " ch
  case "$ch" in
    1) install_n8n ;;
    2) logs_n8n ;;
    3) stop_n8n ;;
    4) start_n8n ;;
    5) restart_n8n ;;
    6) update_n8n ;;
    7) backup_n8n ;;
    8) clear; break ;;
    0) echo "До встречи!"; exit 0 ;;
    *) echo "Неверный выбор"; sleep 1 ;;
  esac
done
root@n8n:~# cat /usr/local/bin/login-menu.sh
#!/usr/bin/env bash
# Интерактивное меню для управления n8n
[[ -t 1 ]] || exit 0
set -euo pipefail

BASE_DIR="/opt/n8n"

pause() { read -n1 -rp $'\n[Enter] Вернуться в меню'; }
confirm() {
  read -rp "$1 [y/N]: " ans
  [[ "${ans:-N}" == [yY] ]] || { echo "Отменено."; return 1; }
}

install_n8n() {
  clear
  echo "[УСТАНОВКА] git clone и запуск установщика..."
  if [[ -d "$HOME/n8n" ]]; then
    echo "Каталог $HOME/n8n уже существует. Пропускаю git clone."
  else
    git clone https://github.com/supersnike/n8n.git "$HOME/n8n"
  fi
  bash "$HOME/n8n/n8n_install.sh"
  pause
}

logs_n8n() {
  clear
  echo "[ЛОГИ] docker logs -f n8n (Ctrl+C чтобы выйти)"
  echo
  docker logs -f n8n || true
  pause
}

stop_n8n() {
  clear
  echo "[ОСТАНОВКА] cd $BASE_DIR && docker compose down"
  confirm "Остановить n8n?" || return
  cd "$BASE_DIR" && docker compose down
  pause
}

start_n8n() {
  clear
  echo "[ЗАПУСК] cd $BASE_DIR && docker compose up -d"
  confirm "Запустить n8n?" || return
  cd "$BASE_DIR" && docker compose up -d
  pause
}

restart_n8n() {
  clear
  echo "[ПЕРЕЗАПУСК] cd $BASE_DIR && docker compose restart"
  confirm "Перезапустить n8n?" || return
  cd "$BASE_DIR" && docker compose restart
  pause
}

update_n8n() {
  clear
  cat <<CMD
[ОБНОВЛЕНИЕ]
cd $BASE_DIR && docker compose pull && docker compose down && docker compose up -d
CMD
  confirm "Обновить n8n до свежих образов?" || return
  cd "$BASE_DIR" && docker compose pull && docker compose down && docker compose up -d
  pause
}

backup_n8n() {
  clear
  echo "[РЕЗЕРВНАЯ КОПИЯ] n8n_data -> /root/n8n-backup-YYYYMMDD.tar.gz"
  confirm "Сделать бэкап сейчас?" || return
  docker run --rm -v n8n_data:/data -v /root:/backup alpine \
    tar czf "/backup/n8n-backup-$(date +%Y%m%d).tar.gz" -C /data .
  ls -lh /root/n8n-backup-*.tar.gz | tail -n 1
  pause
}

while true; do
  clear
  cat <<MENU
╔════════════════════════════════════════╗
║            Меню управления n8n         ║
╠════════════════════════════════════════╣
║ 1) Установка n8n (git clone + install) ║
║ 2) Просмотр логов (docker logs -f n8n) ║
║ 3) Остановка n8n                       ║
║ 4) Запуск n8n                          ║
║ 5) Перезапуск n8n                      ║
║ 6) Обновление n8n                      ║
║ 7) Резервное копирование               ║
║ 8) Перейти в обычный shell             ║
║ 0) Выйти из сессии                     ║
╚════════════════════════════════════════╝
MENU
  read -rp "Выбор: " ch
  case "$ch" in
    1) install_n8n ;;
    2) logs_n8n ;;
    3) stop_n8n ;;
    4) start_n8n ;;
    5) restart_n8n ;;
    6) update_n8n ;;
    7) backup_n8n ;;
    8) clear; break ;;
    0) echo "До встречи!"; exit 0 ;;
    *) echo "Неверный выбор"; sleep 1 ;;
  esac
done
