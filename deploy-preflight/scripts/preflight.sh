#!/usr/bin/env bash
# preflight.sh — chequeo SEMÁFORO antes de deploy / entrega a cliente.
#
# Uso:
#   bash preflight.sh local  <ruta-del-repo>
#   bash preflight.sh remoto <alias-ssh> <dominio>
#
# local  → BLOQUE 1 secretos, .env fuera de git, artefactos de pentest, ruido de repo
# remoto → BLOQUE 3 infra (ufw, puertos, sshd) + BLOQUE 2 headers/HTTPS + BLOQUE 3 DNS
#
# No modifica nada. Solo lectura. Salida: PASS / AVISO / FALLO + resumen.
# Exit: 0 = sin FALLOS · 1 = hay FALLOS · 2 = uso/entorno
set -u

PASS=0; AVISO=0; FALLO=0
say()  { printf "%-6s %s\n" "$1" "$2"; }
pass() { say PASS  "$1"; PASS=$((PASS+1)); }
warn() { say AVISO "$1"; AVISO=$((AVISO+1)); }
fail() { say FALLO "$1"; FALLO=$((FALLO+1)); }

MODO="${1:-}"
[ -z "$MODO" ] && { echo "Uso: preflight.sh local <repo> | remoto <alias-ssh> <dominio>"; exit 2; }

# ---------------------------------------------------------------------------
if [ "$MODO" = "local" ]; then
  REPO="${2:?Uso: preflight.sh local <ruta-del-repo>}"
  cd "$REPO" 2>/dev/null || { echo "ERROR: no existe $REPO"; exit 2; }
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "ERROR: $REPO no es repo git"; exit 2; }
  echo "== PREFLIGHT LOCAL — $(pwd) — $(date '+%F %H:%M') =="

  # --- BLOQUE 1: secretos en git ---
  TOK='(gsk_[A-Za-z0-9]{15,}|ghp_[A-Za-z0-9]{30,}|gho_[A-Za-z0-9]{30,}|sk-ant-[A-Za-z0-9]{15,}|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{10,}|postgres(ql)?://[^" ]+:[^" @]+@)'
  # archivos .env* versionados con nombre distinto de .env (el check de .env va aparte)
  ENVEXTRA=$(git ls-files | grep -E '(^|/)\.env' | grep -vE '(^|/)\.env$|\.example$|\.sample$' | head -10)
  if [ -n "$ENVEXTRA" ]; then fail "BLOQUE1 archivos .env* versionados en git: $(echo "$ENVEXTRA" | tr '\n' ' ')"; else pass "BLOQUE1 sin .env* versionados (salvo .example)"; fi
  # tokens reales en archivos versionados: excluir .git, .env*, dist/build, locks y docs con ejemplo
  HITS=$(git grep -nEI "$TOK" -- . ':(exclude)*.lock' ':(exclude)*.min.js' ':(exclude)package-lock.json' ':(exclude)yarn.lock' ':(exclude)*.md' ':(exclude).env*' ':(exclude)*.env*' 2>/dev/null | grep -vE 'dist/|build/|node_modules/|\.example|:\*\*\*@' | head -10)
  if [ -n "$HITS" ]; then fail "BLOQUE1 tokens con valor literal en el repo ($(echo "$HITS" | wc -l | tr -d ' ') hit(s))"; echo "$HITS" | head -5; else pass "BLOQUE1 sin tokens con valor literal en archivos versionados"; fi

  # asignaciones de variable sensible con VALOR LITERAL real (excluye placeholders, os.getenv, ${VAR:-default}, docs)
  VARS=$(git grep -nEI '(POSTGRES_PASSWORD|DATABASE_URL|JWT_SECRET|API_KEY|SECRET_KEY|SERVICE_ROLE)[[:space:]]*[:=][[:space:]]*["'"'"']?[A-Za-z0-9][A-Za-z0-9_/+=.-]{11,}' -- '*.py' '*.js' '*.ts' '*.yml' '*.yaml' '*.json' '*.sh' '*.env' 2>/dev/null \
    | grep -vE 'example|sample|\.md:|your_|changeme|localhost|user:password|\$\{[A-Z_]|os\.getenv|process\.env|settings\.|config\.|placeholder|xxxx|<[a-z]' | head -10)
  if [ -n "$VARS" ]; then fail "BLOQUE1 variable sensible con valor literal"; echo "$VARS" | head -5; else pass "BLOQUE1 sin asignaciones de secreto con valor literal"; fi
  # .env versionado
  if git ls-files --error-unmatch .env >/dev/null 2>&1; then fail "BLOQUE1 .env ESTÁ versionado en git"; else pass "BLOQUE1 .env no está versionado"; fi
  # .env suelto en el working tree: si NO está ignorado, un `git add .` lo sube (casi-fallo)
  if [ -f .env ]; then
    if git check-ignore -q .env; then pass "BLOQUE1 .env presente y FUERA de git (.gitignore)";
    else fail "BLOQUE1 .env presente y NO ignorado — un 'git add .' lo sube: añadirlo a .gitignore"; fi
  fi
  # .env en el historial
  if git log --all --oneline -- .env 2>/dev/null | grep -q .; then fail "BLOQUE1 .env aparece en el HISTORIAL de git (rotar las claves)"; else pass "BLOQUE1 .env sin historial en git"; fi
  # llaves privadas
  KEYS=$(git ls-files | grep -iE '\.(pem|key|p12|pfx)$|id_rsa|id_ed25519' | head -5)
  [ -n "$KEYS" ] && { warn "BLOQUE1 posibles llaves versionadas: $KEYS"; } || pass "BLOQUE1 sin llaves privadas versionadas"

  # --- BLOQUE 5: limpieza ---
  ART=$(git ls-files | grep -iE '(^|/)(PENTEST|pentest|test-results|token[s]?\.txt|user_token|cookie\.txt|.*\.har|.*dump.*\.sql$|.*backup.*\.sql$|\.DS_Store$)' | head -10)
  [ -n "$ART" ] && { fail "BLOQUE5 artefactos de prueba/backup/OS en el repo: $ART"; } || pass "BLOQUE5 sin artefactos de pentest/backup/.DS_Store versionados"
  if [ -d node_modules ] || [ -d .venv ] || [ -d venv ]; then
    git check-ignore -q node_modules 2>/dev/null || true
  fi
  echo "== RESUMEN LOCAL: $PASS PASS · $AVISO AVISO · $FALLO FALLO =="
  [ "$FALLO" -gt 0 ] && { echo "VEREDICTO: ROJO — corregir antes de deploy."; exit 1; }
  [ "$AVISO" -gt 0 ] && { echo "VEREDICTO: ÁMBAR — revisar avisos."; exit 0; }
  echo "VEREDICTO: VERDE (bloques locales)."; exit 0

# ---------------------------------------------------------------------------
elif [ "$MODO" = "remoto" ]; then
  HOST="${2:?Uso: preflight.sh remoto <alias-ssh> <dominio>}"
  DOM="${3:?Uso: preflight.sh remoto <alias-ssh> <dominio>}"
  echo "== PREFLIGHT REMOTO — $HOST / $DOM — $(date '+%F %H:%M') =="

  SSH_OK=$(ssh -o ConnectTimeout=8 -o BatchMode=yes "$HOST" 'echo OK' 2>/dev/null)
  if [ "$SSH_OK" != "OK" ]; then
    echo "  (ssh $HOST no responde sin password — salto chequeos de host y sigo con externos)"
  else
    UFW=$(ssh -o BatchMode=yes "$HOST" 'sudo -n ufw status 2>/dev/null || ufw status 2>/dev/null' | head -3)
    if echo "$UFW" | grep -qi 'Status: active'; then pass "BLOQUE3 ufw activo"; else fail "BLOQUE3 ufw NO activo (o sudo -n no disponible: revisar a mano)"; fi

    PORTS=$(ssh -o BatchMode=yes "$HOST" 'ss -tlnH 2>/dev/null | awk "{print \$4}"' | sed 's/.*://' | sort -un | tr '\n' ' ')
    MALOS=""
    for p in $PORTS; do case "$p" in 22|80|443|* ) case "$p" in 22|80|443) ;; *) MALOS="$MALOS $p";; esac;; esac; done
    [ -n "$MALOS" ] && fail "BLOQUE3 puertos adicionales en listen:$MALOS (revisar si deben estar)" || pass "BLOQUE3 solo 22/80/443 en listen (o ninguno visible)"

    SSHD=$(ssh -o BatchMode=yes "$HOST" 'grep -hE "^(PermitRootLogin|PasswordAuthentication)" /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null' | sort -u)
    echo "$SSHD" | grep -qiE 'PasswordAuthentication[[:space:]]+yes' && fail "BLOQUE3 SSH acepta password (PasswordAuthentication yes)" || pass "BLOQUE3 SSH sin PasswordAuthentication yes"
    echo "$SSHD" | grep -qiE 'PermitRootLogin[[:space:]]+yes' && fail "BLOQUE3 SSH permite login de root directo" || pass "BLOQUE3 SSH sin root directo (o PermitRootLogin no/prohibit-password)"
    echo "$SSHD" | grep -qiE 'PermitRootLogin' || echo "  (aviso: no se vio PermitRootLogin — valor por defecto de sshd, confirmar)"
  fi

  # --- BLOQUE 2 externo: HTTPS + headers ---
  H=$(curl -sI --max-time 15 "https://$DOM/" 2>/dev/null)
  if [ -z "$H" ]; then fail "BLOQUE2 https://$DOM no responde"; else
    pass "BLOQUE2 https://$DOM responde"
    for hdr in strict-transport-security content-security-policy x-frame-options x-content-type-options; do
      echo "$H" | grep -qi "$hdr" && pass "BLOQUE2 header $hdr" || warn "BLOQUE2 FALTA header $hdr"
    done
  fi
  # CORS preflight
  CORS=$(curl -sI --max-time 12 "https://$DOM/api/" -H "Origin: https://evil.example.com" 2>/dev/null | grep -i access-control-allow-origin | head -1)
  echo "$CORS" | grep -qi 'evil.example.com' && fail "BLOQUE2 CORS refleja origen arbitrario en /api/ → $CORS" || pass "BLOQUE2 CORS sin reflejo en /api/"

  # --- BLOQUE 3: DNS correo (apex, no www) ---
  APEX=$(echo "$DOM" | sed -E 's|^www\.||')
  SPF=$(dig TXT "$APEX" +short 2>/dev/null | grep -i 'v=spf1')
  DMARC=$(dig TXT "_dmarc.$APEX" +short 2>/dev/null | grep -i 'v=DMARC1')
  [ -n "$SPF" ]  && pass "BLOQUE3 SPF publicado en $APEX" || warn "BLOQUE3 sin SPF en $APEX"
  [ -n "$DMARC" ] && pass "BLOQUE3 DMARC publicado ($DMARC)" || warn "BLOQUE3 sin DMARC en $APEX"

  echo "== RESUMEN REMOTO: $PASS PASS · $AVISO AVISO · $FALLO FALLO =="
  [ "$FALLO" -gt 0 ] && { echo "VEREDICTO: ROJO — corregir antes de deploy."; exit 1; }
  [ "$AVISO" -gt 0 ] && { echo "VEREDICTO: ÁMBAR — revisar avisos."; exit 0; }
  echo "VEREDICTO: VERDE (bloques remotos)."; exit 0
else
  echo "ERROR: modo desconocido '$MODO' (usa local|remoto)"; exit 2
fi
