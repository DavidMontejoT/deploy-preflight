# Checklist de 6 bloques — lista copiable por bloque

Usar junto con `scripts/preflight.sh`. El script cubre lo automático; esta lista cubre lo que hay
que mirar con juicio. Marcar pass ✅ / aviso ⚠️ / fallo ❌ y anotar evidencia.

## BLOQUE 1 — Secretos

- [ ] `git ls-files | grep -iE '\.env'` → solo `.env.example` (sin valores).
- [ ] `.gitignore` contiene `.env` y variantes; `git check-ignore -v .env` lo confirma.
- [ ] `.env` no aparece en el historial: `git log --all --oneline -- .env` vacío.
- [ ] `scan-secrets.sh all` (de `git-safe-commits`) sin hallazgos.
- [ ] Sin `ghp_`, `gho_`, `gsk_`, `sk-`, `sk-ant-`, `AKIA`, `xox*`, `postgres://u:p@` con valor real.
- [ ] Cualquier clave pegada en chat → **rotada** y confirmada.
- [ ] En el server: `.env` con `chmod 600`, dueño correcto, fuera del webroot.
- [ ] Claves de deploy SSH: solo `read-only` (deploy key) salvo necesidad, sin `write` al repo.
- [ ] Si hubo fuga histórica: rotar + colapso de historial (`git-safe-commits`), sin force-push destructivo.

## BLOQUE 2 — Config de la aplicación

**Auth / Supabase**
- [ ] `/auth/v1/settings` → `mailer_autoconfirm` no `true` (o justificado), `disable_signup` según negocio.
- [ ] RLS: una tabla pública por accidente no existe (muestrear las 20 primeras con `apikey` y sin Authorization).
- [ ] RPCs que confían en dominio/claim: exigen `email_confirmed_at` o invitación real.
- [ ] Rate limit en login/token/verify (probar 20 intentos → debe haber 429 o lockout).
- [ ] `PUT /auth/v1/user` de password exige `old_password` (probar en staging).
- [ ] Cambio de password → invalida sesiones (`secure_password_change`).

**WordPress**
- [ ] `xmlrpc.php` 403; `?action=register` cerrado; `wp-json/wp/v2/users` sin lista.
- [ ] Plugins sin versión en `readme.txt`; `readme.html` 404.
- [ ] Backups AI1WM no descargables (nginx bloquea `.wpress`, no depende de `.htaccess`).
- [ ] `wp-config.php` 200 vacío = normal; 200 con `<?php` = FUGA.

**Web siempre**
- [ ] HSTS, CSP, X-Frame-Options/`frame-ancestors`, X-Content-Type-Options, Referrer-Policy, Permissions-Policy.
- [ ] CORS: OPTIONS preflight con `Origin: https://evil.example.com` y `Origin: null` en cada endpoint.
- [ ] Formularios: nonce validado (probar nonce inventado), CAPTCHA/honeypot, rate limit.
- [ ] Uploads: magic bytes (no extensión), SVG rechazado, tope de tamaño, EXIF borrado, huérfanos limpiados.
- [ ] Sin `Server:` / `X-Powered-By` / `x-deployment-id` que filtren stack (aviso).
- [ ] `robots.txt` no revela rutas admin (aviso).

## BLOQUE 3 — Infraestructura / host

- [ ] SSH: `PasswordAuthentication no`, sin root directo (o `prohibit-password`), cuenta de deploy.
- [ ] Firewall activo (`ufw status`), y **UFW no bloquea puertos Docker publicados** — publicar en `127.0.0.1` lo interno.
- [ ] `ss -tlnp`: solo 80/443 (+22 si hace falta). Cero DB/Redis/Redis/phpMyAdmin al mundo.
- [ ] HTTPS válido y redirige 80→443; cert vigente.
- [ ] Si hay CDN: `curl --resolve dominio:443:IP_ORIGEN` debe NO servir (o estar protegido) — si sirve, el WAF del CDN es evitable.
- [ ] DNS: A/MX/TXT; SPF/DMARC/DKIM en el apex.
- [ ] Docker: healthcheck, logs rotados, `restart: unless-stopped`, env vía `${VAR}` no literal.
- [ ] Backup automático (cron) y watchdog/alertas si aplica.

## BLOQUE 4 — Operación

- [ ] Backup reciente (<24h DB) y **se restauró alguna vez** (probado en staging o copia).
- [ ] Rollback conocido: SHA de git anterior / imagen anterior / tag. Se puede volver en un comando.
- [ ] Migraciones: backup previo + verificación de aplicación.
- [ ] Deploy incremental, no `up -d --build` a ciegas.
- [ ] Smoke test post-deploy: `/health` 200 + una ruta crítica + revisión de logs sin 500.
- [ ] Cambios disruptivos (restart, firewall, disco): impacto explicado y OK recibido antes.
- [ ] Ventana de deploy / aviso al cliente si hay downtime.

## BLOQUE 5 — Limpieza

- [ ] Cuentas de prueba (pentest/staging) borradas de Auth/DB del entorno real.
- [ ] Datos `test@`, `PENTEST`, `demo` fuera de la base de producción.
- [ ] Artefactos de pentest (`token*.txt`, `cookie.txt`, capturas con sesiones, `*.har`) fuera del repo y de lo público.
- [ ] Emails de prueba a buzones del cliente: documentados.
- [ ] `.env`, backups, `.DS_Store` fuera de directorios servidos por web.
- [ ] Datos sintéticos declarados como tales en demos.

## BLOQUE 6 — Resultado

- [ ] Acta `preflight-YYYY-MM-DD.md` guardada (plantilla en `templates/acta-preflight.md`).
- [ ] Veredicto escrito: 🟢 / 🟡 / 🔴 y decisión de deploy (sí/no) con quién.
- [ ] Bloqueantes con dueño y fecha; avisos con dueño y fecha.
