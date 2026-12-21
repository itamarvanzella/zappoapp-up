#!/usr/bin/env bash
set -e

# ==============================================================================
#  ZappoApp â€” Instalador AutomÃ¡tico Completo para Linux Ubuntu / Debian
#  MÃºltiplos Atendentes, Um SÃ³ WhatsApp Â· 6 Meses GrÃ¡tis Â· Depois VitalÃ­cia
# ==============================================================================

GREEN='\033[1;32m'
CYAN='\033[1;36m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
BOLD='\033[1m'
NC='\033[0m'

DOWNLOAD_URL="https://raw.githubusercontent.com/itamarvanzella/zappoapp-up/main/android/zappoapp-server.tar.gz"
APP_DIR="/opt/zappoapp"
BIN_DIR="/usr/local/bin"

if [ "$(id -u)" -ne 0 ]; then
  echo -e "${RED}Execute este instalador com sudo:${NC}"
  echo -e "  ${BOLD}curl -fsSL https://raw.githubusercontent.com/itamarvanzella/zappoapp-up/main/ubuntu/instalar.sh | sudo bash${NC}"
  exit 1
fi

clear 2>/dev/null || true
echo -e "${CYAN}====================================================================${NC}"
echo -e "${GREEN}${BOLD}   ZAPPOAPP â€” INSTALADOR AUTOMÃTICO PARA LINUX UBUNTU / DEBIAN     ${NC}"
echo -e "${CYAN}====================================================================${NC}"
echo -e "  â€¢ LicenÃ§a: 6 meses (180 dias) grÃ¡tis Â· depois LicenÃ§a VitalÃ­cia"
echo -e "  â€¢ 100% limpo: apenas usuÃ¡rio admin (senha inicial: admin123)"
echo -e "  â€¢ Banco de Dados: SQLite ou PostgreSQL (auto-configurÃ¡vel)"
echo -e "${CYAN}====================================================================${NC}"
echo ""

# 1. AnÃ¡lise de Hardware da mÃ¡quina para recomendaÃ§Ã£o automÃ¡tica
RAM_MB=$(awk '/MemTotal/ {printf "%.0f", $2/1024}' /proc/meminfo 2>/dev/null || echo 2048)
RAM_GB=$(awk "BEGIN {printf \"%.1f\", ${RAM_MB}/1024}")
CPU_CORES=$(nproc 2>/dev/null || echo 2)
DISK_FREE_GB=$(df -BG / | awk 'NR==2 {gsub("G",""); print $4}' 2>/dev/null || echo 10)

if [ "$RAM_MB" -ge 6144 ] && [ "$CPU_CORES" -ge 4 ]; then
  REC_DB="postgres"
  REC_LABEL="PostgreSQL (recomendado para esta mÃ¡quina: ${RAM_GB} GB RAM Â· ${CPU_CORES} nÃºcleos)"
  DEFAULT_CHOICE="2"
else
  REC_DB="sqlite"
  REC_LABEL="SQLite (recomendado para esta mÃ¡quina: ${RAM_GB} GB RAM Â· ${CPU_CORES} nÃºcleos)"
  DEFAULT_CHOICE="1"
fi

echo -e "${CYAN}[1/7] DiagnÃ³stico do Computador:${NC}"
echo -e "  â€¢ MemÃ³ria RAM:      ${BOLD}${RAM_GB} GB${NC}"
echo -e "  â€¢ Processador:      ${BOLD}${CPU_CORES} nÃºcleos${NC}"
echo -e "  â€¢ Disco livre (/):  ${BOLD}${DISK_FREE_GB} GB${NC}"
echo -e "  â€¢ RecomendaÃ§Ã£o:     ${GREEN}${BOLD}${REC_LABEL}${NC}"
echo ""

# 2. Perguntas simples ao usuÃ¡rio
COMPANY_NAME="${ZAPPOAPP_COMPANY:-Minha Empresa}"
SERVER_PORT="${ZAPPOAPP_PORT:-3000}"
DB_CHOICE="${ZAPPOAPP_DB:-$REC_DB}"

if [ "${ZAPPOAPP_NONINTERACTIVE:-0}" != "1" ] && [ -r /dev/tty ]; then
  echo -e "${CYAN}[2/7] ConfiguraÃ§Ã£o Inicial:${NC}"
  printf "  Nome da sua Empresa [%s]: " "$COMPANY_NAME" > /dev/tty
  read -r INPUT_COMPANY < /dev/tty || true
  if [ -n "$INPUT_COMPANY" ]; then
    COMPANY_NAME=$(echo "$INPUT_COMPANY" | tr -d '\r\n"')
  fi

  printf "  Porta do servidor [%s]: " "$SERVER_PORT" > /dev/tty
  read -r INPUT_PORT < /dev/tty || true
  if echo "$INPUT_PORT" | grep -Eq '^[0-9]{4,5}$'; then
    SERVER_PORT="$INPUT_PORT"
  fi

  echo ""
  echo -e "  Escolha o Banco de Dados:"
  echo -e "    ${BOLD}[1]${NC} SQLite     (ultraleve, 1 arquivo, Ã³timo atÃ© ~10 atendentes)"
  echo -e "    ${BOLD}[2]${NC} PostgreSQL (banco corporativo robusto, ideal para alta carga)"
  printf "  OpÃ§Ã£o [padrÃ£o %s]: " "$DEFAULT_CHOICE" > /dev/tty
  read -r INPUT_DB < /dev/tty || true
  if [ "$INPUT_DB" = "1" ]; then
    DB_CHOICE="sqlite"
  elif [ "$INPUT_DB" = "2" ]; then
    DB_CHOICE="postgres"
  else
    DB_CHOICE="$REC_DB"
  fi
fi

COMPANY_NAME=$(echo "$COMPANY_NAME" | tr -d '\r\n"')
if ! echo "$SERVER_PORT" | grep -Eq '^[0-9]{4,5}$'; then
  SERVER_PORT="3000"
fi
echo -e "${GREEN}[OK]${NC} Empresa: ${BOLD}${COMPANY_NAME}${NC} | Porta: ${BOLD}${SERVER_PORT}${NC} | Banco: ${BOLD}${DB_CHOICE}${NC}"

# 3. Instala dependÃªncias base e Node.js v22+
echo -e "\n${CYAN}[3/7] Verificando dependÃªncias e Node.js v22+...${NC}"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y curl ca-certificates gnupg tar openssl lsb-release

CUR_NODE_MAJOR=$(node -v 2>/dev/null | sed 's/^v//' | cut -d. -f1 || echo 0)
if [ "${CUR_NODE_MAJOR:-0}" -lt 22 ]; then
  echo -e "${YELLOW}Instalando Node.js v22 LTS oficial (NodeSource)...${NC}"
  curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
  apt-get install -y nodejs
fi
echo -e "${GREEN}[OK]${NC} Node.js $(node -v) instalado!"

# 4. Configura PostgreSQL automaticamente se escolhido
DATABASE_URL=""
if [ "$DB_CHOICE" = "postgres" ]; then
  echo -e "\n${CYAN}[4/7] Instalando e configurando PostgreSQL automaticamente...${NC}"
  apt-get install -y postgresql postgresql-contrib
  systemctl enable postgresql >/dev/null 2>&1 || true
  systemctl start postgresql

  PG_PASS=""
  if [ -f "$APP_DIR/.env" ]; then
    EXISTING_URL=$(grep -E '^DATABASE_URL=' "$APP_DIR/.env" 2>/dev/null | cut -d= -f2- | tr -d '\r' || true)
    if [ -n "$EXISTING_URL" ]; then
      DATABASE_URL="$EXISTING_URL"
    fi
  fi
  if [ -z "$DATABASE_URL" ]; then
    PG_PASS=$(openssl rand -hex 16)
    su - postgres -c "psql -tAc \"SELECT 1 FROM pg_roles WHERE rolname='zappoapp'\"" | grep -q 1 || \
      su - postgres -c "psql -c \"CREATE USER zappoapp WITH PASSWORD '${PG_PASS}';\""
    su - postgres -c "psql -c \"ALTER USER zappoapp WITH PASSWORD '${PG_PASS}';\""
    su - postgres -c "psql -tAc \"SELECT 1 FROM pg_database WHERE datname='zappoapp'\"" | grep -q 1 || \
      su - postgres -c "createdb -O zappoapp zappoapp"
    DATABASE_URL="postgresql://zappoapp:${PG_PASS}@127.0.0.1:5432/zappoapp"
  fi
  echo -e "${GREEN}[OK]${NC} PostgreSQL pronto e banco 'zappoapp' configurado!"
else
  echo -e "\n${CYAN}[4/7] Banco SQLite nativo selecionado (zero configuraÃ§Ã£o externa).${NC}"
fi

# 5. Para instÃ¢ncia antiga se houver e baixa/extrai pacote limpo
echo -e "\n${CYAN}[5/7] Baixando e instalando arquivos do ZappoApp em ${APP_DIR}...${NC}"
systemctl stop zappoapp 2>/dev/null || true
mkdir -p "$APP_DIR/data"
TMP_TAR="/tmp/zappoapp-ubuntu-download.tar.gz"
curl -fL --progress-bar "$DOWNLOAD_URL" -o "$TMP_TAR"
tar -xzf "$TMP_TAR" -C "$APP_DIR"
rm -f "$TMP_TAR"

cd "$APP_DIR"
npm install --omit=dev --no-audit --no-fund
echo -e "${GREEN}[OK]${NC} Bibliotecas instaladas!"

# 6. Grava .env preservando configuraÃ§Ãµes existentes quando for atualizaÃ§Ã£o
echo -e "\n${CYAN}[6/7] Configurando serviÃ§o systemd e comandos de gestÃ£o...${NC}"
if [ ! -f "$APP_DIR/.env" ]; then
  cat > "$APP_DIR/.env" <<EOF
PORT=${SERVER_PORT}
HOST=0.0.0.0
COMPANY_NAME=${COMPANY_NAME}
DB_ENGINE=${DB_CHOICE}
ALLOW_PUBLIC_PANEL=1
EOF
  if [ -n "$DATABASE_URL" ]; then
    echo "DATABASE_URL=${DATABASE_URL}" >> "$APP_DIR/.env"
  fi
else
  sed -i "s/^PORT=.*/PORT=${SERVER_PORT}/" "$APP_DIR/.env" 2>/dev/null || true
  sed -i "s/^COMPANY_NAME=.*/COMPANY_NAME=${COMPANY_NAME}/" "$APP_DIR/.env" 2>/dev/null || true
  sed -i "s/^DB_ENGINE=.*/DB_ENGINE=${DB_CHOICE}/" "$APP_DIR/.env" 2>/dev/null || true
  if [ -n "$DATABASE_URL" ]; then
    if grep -q '^DATABASE_URL=' "$APP_DIR/.env"; then
      sed -i "s|^DATABASE_URL=.*|DATABASE_URL=${DATABASE_URL}|" "$APP_DIR/.env"
    else
      echo "DATABASE_URL=${DATABASE_URL}" >> "$APP_DIR/.env"
    fi
  fi
fi
chmod 600 "$APP_DIR/.env"

# ServiÃ§o systemd para iniciar automaticamente junto com o Ubuntu
NODE_BIN=$(command -v node)
cat > /etc/systemd/system/zappoapp.service <<EOF
[Unit]
Description=ZappoApp - Central de Atendimento Omnichannel
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${APP_DIR}
ExecStart=${NODE_BIN} src/server.js
Restart=always
RestartSec=4
Environment=NODE_ENV=production
StandardOutput=append:${APP_DIR}/data/server.log
StandardError=append:${APP_DIR}/data/server.log

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable zappoapp >/dev/null 2>&1 || true

# Comandos prÃ¡ticos no terminal Ubuntu
cat > "$BIN_DIR/zappoapp-iniciar" <<'EOF'
#!/usr/bin/env bash
sudo systemctl start zappoapp
echo "ðŸŸ¢ ZappoApp iniciado! Use 'zappoapp-status' para ver os endereÃ§os."
EOF

cat > "$BIN_DIR/zappoapp-parar" <<'EOF'
#!/usr/bin/env bash
sudo systemctl stop zappoapp
echo "â¹ï¸ ZappoApp parado com seguranÃ§a."
EOF

cat > "$BIN_DIR/zappoapp-reiniciar" <<'EOF'
#!/usr/bin/env bash
sudo systemctl restart zappoapp
echo "ðŸ”„ ZappoApp reiniciado!"
EOF

cat > "$BIN_DIR/zappoapp-logs" <<'EOF'
#!/usr/bin/env bash
tail -n 60 -f /opt/zappoapp/data/server.log
EOF

cat > "$BIN_DIR/zappoapp-status" <<'EOF'
#!/usr/bin/env bash
PORT=$(grep -E '^PORT=' /opt/zappoapp/.env 2>/dev/null | cut -d= -f2 | tr -d '\r')
PORT="${PORT:-3000}"
LAN_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
LAN_IP="${LAN_IP:-127.0.0.1}"
if systemctl is-active --quiet zappoapp; then
  echo "ðŸŸ¢ ZappoApp ONLINE (systemd ativo)"
  echo "   Neste computador:        http://127.0.0.1:${PORT}"
  echo "   Outros PCs / Celulares:  http://${LAN_IP}:${PORT}"
else
  echo "ðŸ”´ ZappoApp PARADO. Rode: zappoapp-iniciar"
fi
echo ""
echo "--- Ãšltimas linhas do log ---"
tail -n 12 /opt/zappoapp/data/server.log 2>/dev/null || echo "(sem logs ainda)"
EOF

echo -e "    • ${BOLD}zappoapp-atualizar${NC}   → Atualizar para a última versão do GitHub"
cat > "$BIN_DIR/zappoapp-desinstalar" <<'EOF'
#!/usr/bin/env bash
set -e
if [ "$(id -u)" -ne 0 ]; then
  exec sudo "$0" "$@"
fi
echo "============================================================"
echo "  ZappoApp â€” Desinstalador Completo para Linux Ubuntu"
echo "============================================================"
systemctl stop zappoapp 2>/dev/null || true
systemctl disable zappoapp 2>/dev/null || true
rm -f /etc/systemd/system/zappoapp.service
systemctl daemon-reload 2>/dev/null || true

DEL_DB="n"
if [ "$1" = "--force-delete-db" ]; then
  DEL_DB="s"
elif [ "$1" = "--keep-db" ]; then
  DEL_DB="n"
elif [ -r /dev/tty ]; then
  printf "Deseja tambÃ©m APAGAR todo o banco de dados (SQLite/PostgreSQL), conversas e backups? (s/N): " > /dev/tty
  read -r DEL_DB < /dev/tty || true
fi

rm -f /usr/local/bin/zappoapp-iniciar /usr/local/bin/zappoapp-parar /usr/local/bin/zappoapp-reiniciar /usr/local/bin/zappoapp-status /usr/local/bin/zappoapp-logs /usr/local/bin/zappoapp-desinstalar
rm -f /usr/share/applications/zappoapp.desktop

if echo "$DEL_DB" | grep -Eiq '^(s|sim|y|yes)$'; then
  if command -v psql >/dev/null 2>&1; then
    su - postgres -c "dropdb --if-exists zappoapp" 2>/dev/null || true
    su - postgres -c "dropuser --if-exists zappoapp" 2>/dev/null || true
  fi
  rm -rf /opt/zappoapp
  echo "âœ… ZappoApp e TODO o banco de dados foram removidos sem deixar rastros!"
else
  rm -rf /opt/zappoapp/src /opt/zappoapp/node_modules /opt/zappoapp/package.json /opt/zappoapp/package-lock.json
  echo "âœ… ZappoApp removido! Banco de dados e backups preservados em /opt/zappoapp/data."
fi
EOF

chmod +x "$BIN_DIR/zappoapp-iniciar" "$BIN_DIR/zappoapp-parar" "$BIN_DIR/zappoapp-reiniciar" "$BIN_DIR/zappoapp-status" "$BIN_DIR/zappoapp-logs" "$BIN_DIR/zappoapp-desinstalar"

# Atalho no Menu de Aplicativos (Ubuntu Desktop)
if [ -d /usr/share/applications ]; then
  cat > /usr/share/applications/zappoapp.desktop <<EOF
[Desktop Entry]
Type=Application
Name=ZappoApp
Comment=Central de Atendimento Omnichannel
Exec=xdg-open http://127.0.0.1:${SERVER_PORT}
Icon=${APP_DIR}/src/public/app-icon-192.png
Terminal=false
Categories=Network;Office;
EOF
fi

# Libera porta no firewall UFW se estiver ativo
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -qi "active"; then
  ufw allow "${SERVER_PORT}/tcp" >/dev/null 2>&1 || true
fi

# 7. Inicia o servidor e verifica saÃºde
echo -e "\n${CYAN}[7/7] Iniciando servidor ZappoApp...${NC}"
systemctl restart zappoapp
LAN_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
LAN_IP="${LAN_IP:-127.0.0.1}"

ONLINE=0
for i in $(seq 1 25); do
  if curl -sS --max-time 2 "http://127.0.0.1:${SERVER_PORT}/manual" >/dev/null 2>&1; then
    ONLINE=1
    break
  fi
  sleep 1
done

echo ""
echo -e "${CYAN}====================================================================${NC}"
if [ "$ONLINE" -eq 1 ]; then
  echo -e "${GREEN}${BOLD}  ðŸŽ‰ ZAPPOAPP INSTALADO E RODANDO NO LINUX UBUNTU!${NC}"
else
  echo -e "${YELLOW}${BOLD}  âš ï¸ ZAPPOAPP INSTALADO (inicializando â€” rode 'zappoapp-logs')${NC}"
fi
echo -e "${CYAN}====================================================================${NC}"
echo -e "  ðŸ’» Neste computador:       ${BOLD}http://127.0.0.1:${SERVER_PORT}${NC}"
echo -e "  ðŸŒ Rede local (Wi-Fi/LAN): ${BOLD}http://${LAN_IP}:${SERVER_PORT}${NC}"
echo -e "  ðŸ”‘ Primeiro acesso:        usuÃ¡rio ${BOLD}admin${NC} Â· senha ${BOLD}admin123${NC}"
echo -e "  ðŸ—„ï¸  Banco configurado:      ${BOLD}${DB_CHOICE}${NC}"
echo -e "  ðŸŽ LicenÃ§a:                6 meses grÃ¡tis Â· depois LicenÃ§a VitalÃ­cia"
echo -e ""
echo -e "  Comandos Ãºteis no terminal:"
echo -e "    â€¢ ${BOLD}zappoapp-status${NC}      â†’ Ver status e endereÃ§os"
echo -e "    â€¢ ${BOLD}zappoapp-logs${NC}        â†’ Ver logs em tempo real"
echo -e "    â€¢ ${BOLD}zappoapp-reiniciar${NC}   â†’ Reiniciar o servidor"
echo -e "    â€¢ ${BOLD}zappoapp-parar${NC}       â†’ Parar o servidor"
echo -e "    â€¢ ${BOLD}zappoapp-desinstalar${NC} â†’ Desinstalar (com opÃ§Ã£o de apagar banco)"
echo -e "${CYAN}====================================================================${NC}"
