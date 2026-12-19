# deploy-preflight — ¿está el proyecto en orden antes de clientes?

Skill para agentes CLI que corre **antes de cualquier deploy**: revisa en 6 bloques si el proyecto
está listo para ponerlo frente a un cliente, y devuelve un semáforo **ROJO / ÁMBAR / VERDE** con
evidencia de cada check.

Nació de deploys reales (VPS propio, Docker Compose, sitios de clientes) y de tres pentests a
aplicaciones en producción (vibecode, WordPress, Supabase). El patrón que se repite: el código
funciona y nadie revisó lo que queda abierto al publicar.

## Qué revisa (6 bloques)

| Bloque | Qué mira |
|---|---|
| 1. Secretos | `.env` versionado o en el historial de git, tokens con valor literal (`ghp_`, `gsk_`, `sk-`, `AKIA`…), llaves privadas, credenciales en el repo |
| 2. App | Supabase (auto-confirm, RLS, rate limit, cambio de password), WordPress (xmlrpc, user enum, backups), headers de seguridad, CORS (preflight real), formularios, uploads |
| 3. Infra | SSH solo por llave, firewall, puertos abiertos (y que UFW no bloquea los de Docker), HTTPS, DNS SPF/DMARC, origen expuesto detrás del CDN |
| 4. Operación | Backup reciente **y probado**, rollback conocido, smoke test, migraciones, deploy incremental |
| 5. Limpieza | Cuentas de prueba, datos `test@`/`PENTEST`, artefactos de pentest, `.DS_Store` |
| 6. Acta | Tabla del semáforo + "deploy autorizado: sí/no" |

## Qué contiene

| Archivo | Descripción |
|---|---|
| `deploy-preflight/SKILL.md` | Procedimiento completo: los 6 bloques, severidad calibrada y las reglas de oro |
| `deploy-preflight/scripts/preflight.sh` | Chequeo automático, `local` (repo) y `remoto` (host + dominio). Solo lectura. Exit 1 si hay FALLO |
| `deploy-preflight/templates/acta-preflight.md` | Acta del preflight con semáforo y firma de autorización |
| `deploy-preflight/references/checklist-6-bloques.md` | Lista copiable por bloque, con el comando de cada check |

## Instalación (Hermes Agent)

```bash
cp -r deploy-preflight ~/.hermes/skills/devops/
```

El agente la detecta automáticamente. Se activa con frases como "vamos a hacer deploy",
"¿está lista esta app para clientes?" o "¿está en orden el proyecto?".

## Uso rápido

```bash
# Local: secretos, .env fuera de git, artefactos, archivos .env* versionados
bash deploy-preflight/scripts/preflight.sh local /ruta/del/repo

# Remoto: ufw, puertos, sshd, HTTPS, headers, CORS, SPF/DMARC
bash deploy-preflight/scripts/preflight.sh remoto <alias-ssh> <dominio>

# Escáner complementario (de la skill de seguridad):
bash vibecode-web-hardening/scripts/quick-scan.sh https://<dominio>
```

Salida: líneas `PASS / AVISO / FALLO`, resumen y un **veredicto**:

- 🔴 **ROJO — no deploy.** Hay un bloqueante (secretos expuestos, auth abierta, sin backup/rollback).
- 🟡 **ÁMBAR — deploy con condición.** Queda un pendiente con dueño y fecha.
- 🟢 **VERDE — listo.** Todos los bloques con evidencia.

`AVISO` no bloquea (lo decide el dueño); `FALLO` sí, y el script termina con código 1.

## Reglas de oro

1. Un check que no se vio fallar no cuenta como check: prueba el escáner contra un repo sucio.
2. No deploy sin rollback: si no sabes volver atrás en un comando, no empieces.
3. Backup probado o no hay backup: un dump que nunca se restauró no es un backup.
4. El secreto se rota, no se borra: el archivo borrado sigue en el historial de git.
5. El servidor no es un borrador: nada de cuentas de prueba ni tokens en la base o carpeta pública.
6. Frontera nueva = preflight nuevo: cada dominio, servicio o cliente pasa por el semáforo.

## Cómo se construyó

De lo aprendido desplegando en un VPS propio (hardening, UFW y puertos publicados por Docker,
deploy keys read-only, backups), de auditar tres apps en producción (una SPA Lovable + Supabase,
un WordPress + Elementor detrás de CDN, un CMS) y de la disciplina de commits seguros: secretos
fuera de git, verificación con control negativo, severidad calibrada.

## Licencia

**CC BY-NC 4.0** (Creative Commons Attribution-NonCommercial 4.0 International): puedes
compartir, citar y usar este material internamente; **no está permitido el uso comercial** sin
autorización por escrito del autor. Texto legal completo en `LICENSE`.

## Aviso

Es un chequeo de buenas prácticas, no un pentest ni una garantía. Para aplicaciones con datos
sensibles (personales, pagos, expedientes) se requiere además una auditoría completa y revisión
de cumplimiento normativo (Ley 1581 / GDPR). Uso únicamente sobre sistemas con autorización.
