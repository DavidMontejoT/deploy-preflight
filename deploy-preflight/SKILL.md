---
name: deploy-preflight
description: "Chequeo SEMÁFORO (ROJO/ÁMBAR/VERDE) antes de poner un proyecto frente a clientes: ¿está en orden para deploy? Revisa secretos, config de la app (RLS/Supabase, signup, rate limit, headers, CORS), infra (VPS, puertos, HTTPS), operación (backup probado, rollback, smoke test) y limpieza (cuentas de prueba, artefactos de pentest, datos sintéticos). Incluye script ejecutable preflight.sh (local + remoto) y plantilla de acta. Trigger: «vamos a hacer deploy», «subir a producción», «¿está lista esta app para clientes?», «desplegar», «ponerlo en línea», o antes de cualquier entrega a un cliente — también para sitios de clientes ya en producción (WordPress/Supabase/VPS)."
category: devops
---

# Deploy Preflight — ¿está el proyecto en orden antes de clientes?

Skill que se carga **antes** de cualquier deploy o entrega a un cliente. Reúne lo aprendido en
deploys reales (VPS propio, Docker Compose, sitios de clientes) y en los 3 pentests a sitios
de clientes/colegas (vibecode, WordPress, Supabase). Responde una sola pregunta: **¿puedo
poner esto delante de un cliente sin exponerlo?**

La salida es un **semáforo**:

- 🔴 **ROJO — no deploy.** Hay un bloqueante de seguridad o de datos (secretos expuestos, auth
  abierta, sin backup, sin rollback).
- 🟡 **ÁMBAR — deploy con condición.** Se puede publicar pero queda un pendiente con dueño y
  fecha (headers, CSP, SPF/DMARC, limpieza de cuentas de prueba).
- 🟢 **VERDE — listo.** Todos los bloques en verde, con evidencia de cada check.

Regla dura: **no se dice "deploy OK" sin haber pasado este chequeo y guardado el acta**.

## Cuándo cargar

- "vamos a hacer deploy", "subir a producción", "desplegar", "ponerlo en línea"
- "¿está lista esta app para clientes?", "¿está en orden el proyecto?"
- Antes de entregar un proyecto a un cliente o de abrir un piloto con datos reales
- Antes de salir de un pentest/auditoría: comprobar que las correcciones quedaron aplicadas
- Sitio de cliente ya en producción: revisión periódica (post-deploy / retest)

## Los 6 bloques (ejecutar todos en paralelo antes de tocar producción)

Los bloques 1, 2, 3 y 5 se pueden chequear **en local**; 2, 3 y 4 también **contra el host**.
Usa `scripts/preflight.sh` para la pasada automática y estos puntos para lo que el script no ve.

### BLOQUE 1 — Secretos (bloqueante)

Nada de credenciales en git ni en el proyecto:

```bash
cd <repo> && git ls-files | grep -iE '\.env($|\.)|\.pem$|\.key$|credentials|secret' ; # nada listado = OK
git log --all -p -- .env 2>/dev/null | head -5        # historial sin .env (si sale: fuga ya publicada)
bash ~/.hermes/skills/github/git-safe-commits/scripts/scan-secrets.sh all   # tree + staged + history
```

- `.env` fuera del repo (en `.gitignore` + verificado con `git check-ignore -v .env`).
- **La fuga típica no es `.env` a secas: son los `.env_new`, `.env.bak`, `.env.bak.2026…` que
  alguien versionó "temporalmente".** `git ls-files | grep -E '(^|/)\.env'` tiene que devolver
  solo `.env.example`/`.sample`. Caso real (dic-2026): `CountryHomes2026` tenía 5 `.env*` en git
  con `BIRD_API_KEY`, `BIRD_ACCESS_KEY_ID` y `SECRET_KEY` — la contraseña de `DATABASE_URL`
  llegaba enmascarada por GitHub (`u:***@`), así que el `grep` de tokens no la ve; el archivo
  versionado delata la fuga igual. El script la marca por nombre de archivo, no por contenido.
- Cuidado con el falso positivo del escáner: `API_KEY = ""`, `os.getenv(...)`,
  `settings.BIRD_API_KEY`, `${DB_PASSWORD:-changeme}`, `your_api_key` y `localhost` NO son
  hallazgos. El filtro de `preflight.sh` los excluye; si igual marcan, abrir la línea y mirar el
  valor antes de declarar ROJO (un `API_KEY = settings.X` sí era falso positivo en un test).
- Sin tokens con valor literal en el código: patrones `ghp_`, `gho_`, `gsk_`, `sk-`, `sk-ant-`,
  `AKIA`, `xox[baprs]-`, `postgres://user:pass@`, `JWT_SECRET=...`, `API_KEY=...`.
- Las claves que se pegaron en un chat → **rotarlas** y confirmar.
- En el servidor: `.env` con permisos `600`, owned by deploy (no root), fuera del webroot.
- **Si el repo ya está en GitHub y había un secreto en un commit → ROJO aunque el archivo ya no
  esté**: rotar la clave y seguir `git-safe-commits` (colapso de historial, sin force-push
  destructivo).

### BLOQUE 2 — Config de la aplicación (bloqueante según severidad)

**Si hay Supabase / Lovable (SPA + BaaS):**
```bash
curl -s https://<ref>.supabase.co/auth/v1/settings | jq '{disable_signup,mailer_autoconfirm,external}'
# mailer_autoconfirm:true → ALTO: signup con email ajeno; si además hay RPC que confía en el dominio del correo → CRÍTICO
```
- RLS triage: `GET /rest/v1/<tabla>?select=*&limit=2` con `apikey` y **SIN** header
  `Authorization` (nunca `Bearer ` vacío → PGRST301 corrompe la matriz): `[]` = con RLS,
  filas = pública, `42501` = bloqueada.
- `PUT /auth/v1/user {password}` sin `old_password` → si responde 200, cambio de clave sin
  verificación (ALTO).
- Rate limiting split: `/token` y `/verify` pueden no tener ningún 429 (send-side tiene cooldown).

**Si es WordPress:**
- `xmlrpc.php` bloqueado (403), `?action=register` cerrado, `wp-json/wp/v2/users` sin lista de
  usuarios, `readme.txt` de plugins sin versión expuesta, backups AI1WM no descargables
  (`.htaccess` no aplica en nginx), `wp-config.php` 200 vacío = normal (no es fuga).

**Headers (siempre):** HSTS, CSP, X-Frame-Options / `frame-ancestors`, X-Content-Type-Options,
Referrer-Policy, Permissions-Policy. Falta → ÁMBAR (es la típica que "otro día" queda pendiente).
**CORS:** probar OPTIONS preflight con `Origin: https://evil.example.com` y `Origin: null` en
cada endpoint; nunca asumir "no hay CORS" por la ausencia de ACAO en un GET.
**Formularios:** nonce de verdad (probar con nonce inventado), CAPTCHA/honeypot, rate limit.
**Uploads:** tipo por magic bytes (no por extensión), SVG rechazado, tope de tamaño, EXIF
borrado, archivos huérfanos limpiados.

### BLOQUE 3 — Infraestructura / host (bloqueante si está abierto a internet)

```bash
ssh <host> "sudo ufw status; ss -tlnp; grep -E '^(PermitRootLogin|PasswordAuthentication)' /etc/ssh/sshd_config"
```

- SSH: solo llaves (`PasswordAuthentication no`), sin root directo (o `PermitRootLogin
  prohibit-password`), cuenta de deploy dedicada.
- Firewall: `ufw` activo **y recordar que UFW no bloquea los puertos publicados por Docker**
  (publicados por DNAT saltan INPUT). Publicar en `127.0.0.1` lo que no necesita internet.
- Puertos abiertos: solo 80/443 (y 22 si el SSH es público). Nada de MySQL/Postgres/Redis/
  phpMyAdmin al mundo. Si hay phpMyAdmin, restringir por IP o VPN.
- HTTPS válido (cert vigente, sin errores), redirección 80→443, HSTS.
- Si hay CDN: probar acceso directo al origen (`curl -sk --resolve dominio:443:IP_ORIGEN`) —
  si responde, el WAF/rate-limit del CDN es evitable.
- DNS: SPF, DKIM y DMARC publicados en el **apex**, no en `www`.
- Docker: `docker ps` sin contenedores expuestos sin querer, contenedor con healthcheck,
  logs rotados, sin `env` con secretos visibles en el compose (`${VAR}` del `.env`, no literal).

### BLOQUE 4 — Operación: backup, rollback, salud (bloqueante)

- **Backup reciente y probado** (no solo "hay backup"): restore de prueba hecho, fecha < 24h
  para bases de datos. `docker compose exec -T db pg_dump | gzip > backup-$(date +%F).sql.gz`.
- **Rollback posible**: sabes qué comando revierte (git SHA anterior, imagen anterior, tag de
  imagen), y lo dices antes de tocar producción.
- **Smoke test post-deploy**: health endpoint + una ruta crítica real + revisar logs (sin 500).
- Migraciones: si las hay, backup previo + verificación de que aplicaron (`SELECT` de la tabla
  de migraciones).
- Sin downtime accidental: deploy incremental (`--no-deps --force-recreate` del servicio
  afectado), no `up -d --build` a ciegas.
- **Cambios disruptivos** (restart, firewall, disco): explicar impacto y pedir OK antes.

### BLOQUE 5 — Limpieza (bloqueante si quedan cuentas/datos de prueba)

- Cuentas de prueba creadas en pentests (email/rol) → listadas y borradas del dashboard/Auth.
- Datos de prueba en la base real (registros `test@`, `PENTEST`, `demo`) → borrados o en
  staging, no en producción.
- Artefactos de pentest (token dump, `cookie.txt`, `user_token*.txt`, capturas con sesiones) →
  fuera del repo y de la carpeta pública.
- Emails de prueba enviados a buzones de cliente → documentados en el acta.
- `.env`/backups/.DS_Store nunca en carpetas estáticas servidas.

### BLOQUE 6 — Resultado (acta)

Guardar `preflight-YYYY-MM-DD.md` con:

| Bloque | Estado | Evidencia (comando/salida) |
|---|---|---|
| 1 Secretos | 🟢/🟡/🔴 | ... |
| 2 App | | |
| 3 Infra | | |
| 4 Operación | | |
| 5 Limpieza | | |
| **VEREDICTO** | **🟢 ÁMBAR 🔴** | |

Y una línea de "**Deploy autorizado**: sí/no · fecha · quién".

## Severidad calibrada (lo que evita alarmar de más)

De `vibecode-web-hardening` (releer si hay dudas):
- anon key / claves públicas en el bundle de una SPA = **INFO** (públicas por diseño); lo real
  es si RLS deja hacer operaciones indebidas.
- Ausencia de ACAO en un GET ≠ "no hay CORS": probar preflight.
- Sin SPF/DMARC = **BAJO** (protección ausente), no "spoofing demostrado".
- Formulario roto por RLS = funcional/disponibilidad, no seguridad.
- "sin rate limit" solo se afirma tras probar cada endpoint por separado.
- Secreta la clave → se rotó, no se borró el archivo. El secreto sigue comprometido.

## Uso del script

```bash
# Local (repo): secretos + .env fuera + artefactos + hallazgos en git
bash ~/.hermes/skills/devops/deploy-preflight/scripts/preflight.sh local <ruta-del-repo>

# Remoto (host con SSH permitido): firewall, puertos, sshd, HTTPS, headers, DNS
bash ~/.hermes/skills/devops/deploy-preflight/scripts/preflight.sh remoto <alias-ssh> <dominio>

# Y el escáner de seguridad de la web (ya existente):
bash ~/.hermes/skills/security/vibecode-web-hardening/scripts/quick-scan.sh https://<dominio>
```

`preflight.sh` imprime `PASS/AVISO/FALLO` con resumen y **exit code 1 si hay FALLO** (0 si no).
Lo `AVISO` (ÁMBAR) queda para la decisión del dueño, no bloquea.

## Reglas de oro (aprendidas a golpes)

1. **Un check que no se vio fallar no cuenta como check.** Prueba el escáner contra un repo
   sucio (control negativo) antes de confiar en su PASS.
2. **No deploy sin rollback.** Si no sabes volver atrás en un comando, no empieces.
3. **Backup probado o no hay backup.** Un dump que nunca se restauró no es un backup.
4. **El secreto se rota, no se borra.** Un archivo borrado sigue en el historial de git.
5. **El servidor no es un borrador.** Nada de `test@`, `PENTEST`, cuentas del pentest ni tokens
   en la base o carpeta pública.
6. **Frontera nueva = preflight nuevo.** Cada nuevo dominio, subdominio, servicio o cliente
   pasa por el semáforo antes del primer deploy.
7. **Placeholders no son secretos.** Un valor que dice `your_api_key`, `changeme`, `""`,
   `os.getenv(...)` o `${VAR:-default}` no es un hallazgo; el filtro del script los excluye.
   Si el script marca algo, abrir la línea antes de declarar ROJO.
8. **El chequeo remoto depende de la red.** Si `ssh` no responde y `https://` da timeout,
   el script cae a `FALLO https no responde` — eso puede ser el host caído o tu red filtrada,
   no un veredicto sobre la app. Confirmar con `dig` + `curl -v` antes de reportar ROJO.

## Archivos

- `scripts/preflight.sh` — chequeo local + remoto (sin dependencias más allá de bash, git, curl, dig, ssh).
- `templates/acta-preflight.md` — plantilla del acta con el semáforo y el veredicto.
- `references/checklist-6-bloques.md` — la lista completa copiable por bloque, con el comando de cada uno.
