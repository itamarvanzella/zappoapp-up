#!/data/data/com.termux/files/usr/bin/env bash
set -e

# ==============================================================================
#  ZappoApp — Instalador Automatico para Celular Android como Servidor (Termux)
#  Múltiplos Atendentes, Um Só WhatsApp · 6 Meses Grátis · Depois Vitalícia
# ==============================================================================

GREEN='\033[1;32m'
CYAN='\033[1;36m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
BOLD='\033[1m'
NC='\033[0m'

DOWNLOAD_URL="https://raw.githubusercontent.com/itamarvanzella/zappoapp-up/main/android/zappoapp-server.tar.gz"
APP_DIR="$HOME/zappoapp"
BIN_DIR="${PREFIX:-/usr/local}/bin"

report_progress() {
  local pct="$1"
  local msg="$2"
  local state="${3:-running}"
  if [ -n "${ZAPPOAPP_PROGRESS_URL:-}" ] && command -v curl >/dev/null 2>&1; then
    curl -fsS --max-time 2 -G "$ZAPPOAPP_PROGRESS_URL" \
      --data-urlencode "op=install" \
      --data-urlencode "pct=$pct" \
      --data-urlencode "msg=$msg" \
      --data-urlencode "state=$state" >/dev/null 2>&1 || true
  fi
}

on_install_error() {
  local code="$?"
  report_progress "0" "Erro durante a instalação (código $code). Abra os logs no Termux." "error"
  exit "$code"
}
trap on_install_error ERR

report_progress "5" "Preparando ambiente no celular Android..." "running"

clear 2>/dev/null || true
echo -e "${CYAN}==============================================================${NC}"
echo -e "${GREEN}${BOLD}   ZAPPOAPP — TRANSFORMANDO SEU CELULAR EM SERVIDOR LOCAL     ${NC}"
echo -e "${CYAN}==============================================================${NC}"
echo -e "  • Banco de Dados: SQLite (otimizado para Android)"
echo -e "  • Licença: 6 meses grátis · depois Licença Vitalícia"
echo -e "  • 100% limpo: apenas usuário admin (senha inicial: admin123)"
echo -e "${CYAN}==============================================================${NC}"
echo ""

# Verifica se está no Termux ou Linux
IS_TERMUX=0
if [ -n "$TERMUX_VERSION" ] || [ -d "/data/data/com.termux" ]; then
  IS_TERMUX=1
fi

# 1. Mantém CPU acordada no Android
if [ "$IS_TERMUX" -eq 1 ] && command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock || true
  echo -e "${GREEN}[OK]${NC} WakeLock ativado (evita o celular dormir e derrubar o servidor)."
fi

# 2. Atualiza pacotes base (evita erro de libc++ no Android) e instala Node.js leve (sem prompts)
report_progress "15" "Verificando Node.js e ferramentas do Termux..." "running"
echo -e "\n${CYAN}[1/6] Verificando/instalando Node.js no Termux (aguarde)...${NC}"
if [ "$IS_TERMUX" -eq 1 ]; then
  export DEBIAN_FRONTEND=noninteractive
  APT_OPTS=(-y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold")
  CUR_NODE_MAJOR=$(node -v 2>/dev/null | sed 's/^v//' | cut -d. -f1 || echo 0)
  if [ "${CUR_NODE_MAJOR:-0}" -ge 22 ] && command -v npm >/dev/null 2>&1 && command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1; then
    echo -e "${GREEN}[OK]${NC} Node.js $(node -v) e ferramentas já estão instalados — pulando atualização demorada do Termux."
    report_progress "30" "Node.js $(node -v) já instalado! Preparando atualização..." "running"
  else
    # Se uma tentativa anterior deixou ffmpeg quebrado no dpkg, limpa para não travar o apt
    if dpkg -s ffmpeg 2>/dev/null | grep -qiE "half-configured|unpacked|reinstreq"; then
      dpkg --remove --force-remove-reinstreq ffmpeg >/dev/null 2>&1 || true
    fi
    dpkg --configure -a >/dev/null 2>&1 || true
    apt-get update -y || pkg update -y || true
    apt-get upgrade "${APT_OPTS[@]}" || true
    apt-get install "${APT_OPTS[@]}" nodejs openssl curl tar procps || true
    dpkg --configure -a >/dev/null 2>&1 || true
  fi
else
  if ! command -v node >/dev/null 2>&1; then
    echo -e "${RED}ERRO: Node.js não encontrado. Instale Node.js v22+ primeiro.${NC}"
    exit 1
  fi
fi

NODE_VER=$(node -v 2>/dev/null || echo "v0")
NODE_MAJOR=$(echo "$NODE_VER" | sed 's/^v//' | cut -d. -f1)
echo -e "${GREEN}[OK]${NC} Node.js instalado: ${BOLD}${NODE_VER}${NC}"
if [ "${NODE_MAJOR:-0}" -lt 22 ]; then
  echo -e "${RED}AVISO: O ZappoApp precisa do Node.js v22 ou superior (detectado: $NODE_VER).${NC}"
  echo -e "${YELLOW}Se você baixou o Termux da Play Store, desinstale e baixe o Termux oficial do F-Droid!${NC}"
  exit 1
fi

# 3. Pergunta Nome da Empresa e Porta (ou usa variáveis vindas do App APK em segundo plano)
COMPANY_NAME="${ZAPPOAPP_COMPANY:-Minha Empresa}"
SERVER_PORT="${ZAPPOAPP_PORT:-3000}"
echo -e "\n${CYAN}[2/6] Configuração inicial da empresa:${NC}"
if [ "${ZAPPOAPP_NONINTERACTIVE:-0}" != "1" ] && [ -r /dev/tty ]; then
  printf "  Nome da sua Empresa [%s]: " "$COMPANY_NAME" > /dev/tty
  read -r INPUT_COMPANY < /dev/tty || true
  if [ -n "$INPUT_COMPANY" ]; then
    COMPANY_NAME=$(echo "$INPUT_COMPANY" | tr -d '\r\n"')
  fi
  printf "  Porta do servidor local [%s]: " "$SERVER_PORT" > /dev/tty
  read -r INPUT_PORT < /dev/tty || true
  if echo "$INPUT_PORT" | grep -Eq '^[0-9]{4,5}$'; then
    SERVER_PORT="$INPUT_PORT"
  fi
fi
COMPANY_NAME=$(echo "$COMPANY_NAME" | tr -d '\r\n"')
if ! echo "$SERVER_PORT" | grep -Eq '^[0-9]{4,5}$'; then
  SERVER_PORT="3000"
fi
echo -e "${GREEN}[OK]${NC} Empresa: ${BOLD}${COMPANY_NAME}${NC} | Porta: ${BOLD}${SERVER_PORT}${NC}"

# Para instância anterior se estiver atualizando (compatível com nomes antigos e novos)
report_progress "35" "Parando instância anterior (se houver)..." "running"
if [ -x "$BIN_DIR/zappoapp-parar" ]; then
  "$BIN_DIR/zappoapp-parar" >/dev/null 2>&1 || true
elif [ -x "$BIN_DIR/zappo-parar" ]; then
  "$BIN_DIR/zappo-parar" >/dev/null 2>&1 || true
fi
pkill -f '[n]ode src/server.js' 2>/dev/null || true
pkill -f '[r]un-watchdog.sh' 2>/dev/null || true
rm -f "$BIN_DIR/zappo-iniciar" "$BIN_DIR/zappo-parar" "$BIN_DIR/zappo-status" "$BIN_DIR/zappo-logs" "$BIN_DIR/zappo-desinstalar"

# 4. Baixa e extrai o pacote limpo do ZappoApp
report_progress "45" "Baixando pacote do ZappoApp..." "running"
echo -e "\n${CYAN}[3/6] Baixando ZappoApp (versão servidor Android)...${NC}"
mkdir -p "$APP_DIR"
TMP_TAR="$HOME/.zappoapp-download.tar.gz"
curl -fL --progress-bar "$DOWNLOAD_URL" -o "$TMP_TAR"
tar -xzf "$TMP_TAR" -C "$APP_DIR"
rm -f "$TMP_TAR"
echo -e "${GREEN}[OK]${NC} Arquivos extraídos em $APP_DIR"

# 5. Instala bibliotecas Node.js (omitindo dev e opcionais x64 como ffmpeg-static)
report_progress "65" "Instalando bibliotecas do ZappoApp (aguarde 1-2 min)..." "running"
echo -e "\n${CYAN}[4/6] Instalando bibliotecas do ZappoApp (pode levar 1-3 min no celular)...${NC}"
cd "$APP_DIR"
npm install --omit=dev --omit=optional --no-audit --no-fund
echo -e "${GREEN}[OK]${NC} Bibliotecas instaladas!"

# 6. Grava .env e cria scripts de controle fáceis
report_progress "85" "Criando configurações, comandos e banco SQLite..." "running"
echo -e "\n${CYAN}[5/6] Criando configurações e atalhos (zappoapp-iniciar, zappoapp-parar, zappoapp-status, zappoapp-desinstalar)...${NC}"
mkdir -p "$APP_DIR/data"

if [ ! -f "$APP_DIR/.env" ]; then
  cat > "$APP_DIR/.env" <<EOF
PORT=${SERVER_PORT}
HOST=0.0.0.0
COMPANY_NAME=${COMPANY_NAME}
DB_ENGINE=sqlite
ALLOW_PUBLIC_PANEL=1
EOF
else
  # Atualiza empresa e porta mantendo restante
  sed -i "s/^PORT=.*/PORT=${SERVER_PORT}/" "$APP_DIR/.env" 2>/dev/null || true
  sed -i "s/^COMPANY_NAME=.*/COMPANY_NAME=${COMPANY_NAME}/" "$APP_DIR/.env" 2>/dev/null || true
fi

# Script watchdog (mantém servidor vivo mesmo se houver queda temporária)
cat > "$APP_DIR/run-watchdog.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/env bash
APP_DIR="$HOME/zappoapp"
PID_FILE="$APP_DIR/data/zappoapp.pid"
LOG_FILE="$APP_DIR/data/server.log"
mkdir -p "$APP_DIR/data"
cd "$APP_DIR"
echo $$ > "$PID_FILE"
if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock || true
fi
while [ -f "$PID_FILE" ]; do
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] Iniciando ZappoApp..." >> "$LOG_FILE"
  node src/server.js >> "$LOG_FILE" 2>&1 || true
  if [ ! -f "$PID_FILE" ]; then
    break
  fi
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] Servidor encerrado. Reiniciando em 3 segundos..." >> "$LOG_FILE"
  sleep 3
done
EOF
chmod +x "$APP_DIR/run-watchdog.sh"

# Função auxiliar de detecção de IP Wi-Fi no Android
cat > "$APP_DIR/get-lan-ip.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/env bash
IP=""
if command -v ip >/dev/null 2>&1; then
  IP=$(ip -4 addr show wlan0 2>/dev/null | grep -oE 'inet [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | awk '{print $2}' | head -n 1)
fi
if [ -z "$IP" ] && command -v ifconfig >/dev/null 2>&1; then
  IP=$(ifconfig wlan0 2>/dev/null | grep -oE 'inet (addr:)?[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | sed 's/inet //;s/addr://' | head -n 1)
fi
if [ -z "$IP" ]; then
  IP=$(node -e "const os=require('os'); for(const list of Object.values(os.networkInterfaces())){ for(const n of list||[]){ if(n.family==='IPv4'&&!n.internal){ console.log(n.address); process.exit(0); } } }" 2>/dev/null || true)
fi
echo "${IP:-127.0.0.1}"
EOF
chmod +x "$APP_DIR/get-lan-ip.sh"

mkdir -p "$BIN_DIR"

# Comando: zappoapp-iniciar
cat > "$BIN_DIR/zappoapp-iniciar" <<'EOF'
#!/data/data/com.termux/files/usr/bin/env bash
APP_DIR="$HOME/zappoapp"
PID_FILE="$APP_DIR/data/zappoapp.pid"
PORT=$(grep -E '^PORT=' "$APP_DIR/.env" 2>/dev/null | cut -d= -f2 | tr -d '\r')
PORT="${PORT:-3000}"

if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE" 2>/dev/null)" 2>/dev/null; then
  LAN_IP=$("$APP_DIR/get-lan-ip.sh")
  echo "✅ ZappoApp já está rodando!"
  echo "   Neste celular:           http://127.0.0.1:${PORT}"
  echo "   Outros aparelhos (Wi-Fi): http://${LAN_IP}:${PORT}"
  exit 0
fi

if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock || true
fi

nohup "$APP_DIR/run-watchdog.sh" >/dev/null 2>&1 &
echo "⏳ Iniciando servidor ZappoApp..."
for i in $(seq 1 25); do
  if curl -sS --max-time 1 "http://127.0.0.1:${PORT}/manual" >/dev/null 2>&1; then
    LAN_IP=$("$APP_DIR/get-lan-ip.sh")
    echo ""
    echo "============================================================"
    echo "  ✅ ZAPPOAPP ONLINE NO SEU CELULAR SERVIDOR!"
    echo "============================================================"
    echo "  📱 Abrir neste celular:        http://127.0.0.1:${PORT}"
    echo "  🌐 Abrir em outros celulares"
    echo "     e PCs no mesmo Wi-Fi:       http://${LAN_IP}:${PORT}"
    echo "  📖 Manual passo a passo:       http://127.0.0.1:${PORT}/manual"
    echo "============================================================"
    exit 0
  fi
  sleep 1
done
echo "⚠️ O servidor ainda está inicializando. Use 'zappoapp-logs' para acompanhar."
EOF
chmod +x "$BIN_DIR/zappoapp-iniciar"

# Comando: zappoapp-parar
cat > "$BIN_DIR/zappoapp-parar" <<'EOF'
#!/data/data/com.termux/files/usr/bin/env bash
APP_DIR="$HOME/zappoapp"
PID_FILE="$APP_DIR/data/zappoapp.pid"
if [ -f "$PID_FILE" ]; then
  WPID=$(cat "$PID_FILE" 2>/dev/null || true)
  rm -f "$PID_FILE"
  [ -n "$WPID" ] && kill "$WPID" 2>/dev/null || true
fi
pkill -f "[n]ode src/server.js" 2>/dev/null || true
pkill -f "[r]un-watchdog.sh" 2>/dev/null || true
if command -v termux-wake-unlock >/dev/null 2>&1; then
  termux-wake-unlock || true
fi
echo "⏹️ Servidor ZappoApp parado com segurança."
EOF
chmod +x "$BIN_DIR/zappoapp-parar"

# Comando: zappoapp-status
cat > "$BIN_DIR/zappoapp-status" <<'EOF'
#!/data/data/com.termux/files/usr/bin/env bash
APP_DIR="$HOME/zappoapp"
PORT=$(grep -E '^PORT=' "$APP_DIR/.env" 2>/dev/null | cut -d= -f2 | tr -d '\r')
PORT="${PORT:-3000}"
LAN_IP=$("$APP_DIR/get-lan-ip.sh")
if curl -sS --max-time 2 "http://127.0.0.1:${PORT}/manual" >/dev/null 2>&1; then
  echo "🟢 ZappoApp ONLINE!"
  echo "   Neste celular:            http://127.0.0.1:${PORT}"
  echo "   Outros aparelhos (Wi-Fi): http://${LAN_IP}:${PORT}"
else
  echo "🔴 ZappoApp PARADO. Digite: zappoapp-iniciar"
fi
echo ""
echo "--- Últimas linhas do log ---"
tail -n 12 "$APP_DIR/data/server.log" 2>/dev/null || echo "(sem logs ainda)"
EOF
chmod +x "$BIN_DIR/zappoapp-status"

# Comando: zappoapp-logs
cat > "$BIN_DIR/zappoapp-logs" <<'EOF'
#!/data/data/com.termux/files/usr/bin/env bash
tail -n 40 -f "$HOME/zappoapp/data/server.log"
EOF
chmod +x "$BIN_DIR/zappoapp-logs"

# Comando: zappoapp-desinstalar (limpo, com opção de apagar banco de dados — suporta --force-delete-db e --keep-db em segundo plano!)
cat > "$BIN_DIR/zappoapp-desinstalar" <<'EOF'
#!/data/data/com.termux/files/usr/bin/env bash
APP_DIR="$HOME/zappoapp"
BIN_DIR="${PREFIX:-/usr/local}/bin"

rep_uninst() {
  if [ -n "${ZAPPOAPP_PROGRESS_URL:-}" ] && command -v curl >/dev/null 2>&1; then
    curl -fsS --max-time 2 -G "$ZAPPOAPP_PROGRESS_URL" \
      --data-urlencode "op=uninstall" \
      --data-urlencode "pct=$1" \
      --data-urlencode "msg=$2" \
      --data-urlencode "state=${3:-running}" >/dev/null 2>&1 || true
  fi
}

echo "============================================================"
echo "  ZappoApp — Desinstalador do Servidor Android"
echo "============================================================"
rep_uninst "20" "Parando servidor ZappoApp..." "running"
zappoapp-parar 2>/dev/null || zappo-parar 2>/dev/null || true

DEL_DB="n"
if [ "$1" = "--force-delete-db" ]; then
  DEL_DB="s"
elif [ "$1" = "--keep-db" ]; then
  DEL_DB="n"
elif [ -r /dev/tty ]; then
  printf "Deseja também APAGAR o banco de dados, conversas, sessões WhatsApp e backups? (s/N): " > /dev/tty
  read -r DEL_DB < /dev/tty || true
fi

rep_uninst "55" "Removendo comandos e atalhos..." "running"
rm -f "$HOME/.termux/boot/zappoapp.sh"
rm -f "$HOME/.shortcuts/Iniciar ZappoApp" "$HOME/.shortcuts/Parar ZappoApp" "$HOME/.shortcuts/Status ZappoApp"
rm -f "$BIN_DIR/zappo-iniciar" "$BIN_DIR/zappo-parar" "$BIN_DIR/zappo-status" "$BIN_DIR/zappo-logs" "$BIN_DIR/zappo-desinstalar"
rm -f "$BIN_DIR/zappoapp-iniciar" "$BIN_DIR/zappoapp-parar" "$BIN_DIR/zappoapp-status" "$BIN_DIR/zappoapp-logs" "$BIN_DIR/zappoapp-desinstalar"

if echo "$DEL_DB" | grep -Eiq '^(s|sim|y|yes)$'; then
  rep_uninst "85" "Apagando banco de dados, conversas e backups..." "running"
  rm -rf "$APP_DIR"
  rep_uninst "100" "ZappoApp e banco de dados removidos sem deixar rastros!" "done"
  echo "✅ ZappoApp e TODO o banco de dados foram removidos sem deixar rastros!"
else
  rep_uninst "85" "Removendo programa (mantendo banco de dados)..." "running"
  rm -rf "$APP_DIR/src" "$APP_DIR/node_modules" "$APP_DIR/package.json" "$APP_DIR/package-lock.json" "$APP_DIR/run-watchdog.sh" "$APP_DIR/get-lan-ip.sh" "$APP_DIR/android-server"
  rep_uninst "100" "ZappoApp desinstalado! Banco de dados preservado em ~/zappoapp/data." "done"
  echo "✅ ZappoApp desinstalado! Seus dados e backups foram preservados em $APP_DIR/data"
fi
EOF
chmod +x "$BIN_DIR/zappoapp-desinstalar"

# Habilita controle pelo App Gestor ZappoApp-Servidor.apk (Termux RUN_COMMAND)
mkdir -p "$HOME/.termux"
TERMUX_PROPS="$HOME/.termux/termux.properties"
if [ ! -f "$TERMUX_PROPS" ] || ! grep -Eq '^[[:space:]]*allow-external-apps[[:space:]]*=[[:space:]]*true' "$TERMUX_PROPS"; then
  echo "allow-external-apps = true" >> "$TERMUX_PROPS"
fi
if command -v termux-reload-settings >/dev/null 2>&1; then
  termux-reload-settings >/dev/null 2>&1 || true
fi

# Auto-start (Termux:Boot) e Atalhos na Tela Inicial (Termux:Widget)
mkdir -p "$HOME/.termux/boot" "$HOME/.shortcuts"
cat > "$HOME/.termux/boot/zappoapp.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/env bash
sleep 5
zappoapp-iniciar >/dev/null 2>&1 &
EOF
chmod +x "$HOME/.termux/boot/zappoapp.sh"

printf '#!/data/data/com.termux/files/usr/bin/env bash\nzappoapp-iniciar\nread -p "Pressione Enter para fechar..."\n' > "$HOME/.shortcuts/Iniciar ZappoApp"
printf '#!/data/data/com.termux/files/usr/bin/env bash\nzappoapp-parar\nread -p "Pressione Enter para fechar..."\n' > "$HOME/.shortcuts/Parar ZappoApp"
printf '#!/data/data/com.termux/files/usr/bin/env bash\nzappoapp-status\nread -p "Pressione Enter para fechar..."\n' > "$HOME/.shortcuts/Status ZappoApp"
chmod +x "$HOME/.shortcuts/Iniciar ZappoApp" "$HOME/.shortcuts/Parar ZappoApp" "$HOME/.shortcuts/Status ZappoApp"

# 7. Inicia o ZappoApp agora!
report_progress "95" "Iniciando servidor ZappoApp no celular..." "running"
echo -e "\n${CYAN}[6/6] Iniciando ZappoApp pela primeira vez...${NC}"
"$BIN_DIR/zappoapp-iniciar"
report_progress "100" "ZappoApp instalado e online! Pronto para usar." "done"

echo ""
echo -e "${YELLOW}🔑 PRIMEIRO ACESSO:${NC}"
echo -e "   Usuário:       ${BOLD}admin${NC}"
echo -e "   Senha inicial: ${BOLD}admin123${NC}  (o sistema pedirá para criar sua senha pessoal)"
echo ""
echo -e "${YELLOW}⚡ DICA IMPORTANTE PARA O CELULAR NÃO DERRUBAR O SERVIDOR:${NC}"
echo -e "   1. Vá em Configurações do Android → Apps → Termux → Bateria → marque ${BOLD}Sem restrições${NC}."
echo -e "   2. Mantenha o celular ligado no carregador e no Wi-Fi da empresa."
echo ""
echo -e "${CYAN}🛠️ Comandos prontos no Termux:${NC}"
echo -e "   ${BOLD}zappoapp-iniciar${NC}     → Liga o servidor e mostra o IP do Wi-Fi"
echo -e "   ${BOLD}zappoapp-parar${NC}       → Desliga o servidor"
echo -e "   ${BOLD}zappoapp-status${NC}      → Vê se está online e mostra o endereço"
echo -e "   ${BOLD}zappoapp-desinstalar${NC} → Desinstala (com opção de apagar banco)"
echo ""
