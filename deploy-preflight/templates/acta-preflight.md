# Acta de Preflight — <proyecto>

**Fecha:** YYYY-MM-DD HH:MM
**Proyecto / repo:** <ruta o repo>
**Destino:** <dominio / VPS / cliente>
**Quién lo corre:** <nombre>
**Comando usado:** `bash ~/.hermes/skills/devops/deploy-preflight/scripts/preflight.sh local <repo>` + `remoto <alias> <dominio>`

## Semáforo

| Bloque | Estado | Evidencia (comando / salida) |
|---|---|---|
| 1. Secretos (git, .env, tokens) | 🟢/🟡/🔴 | |
| 2. Config app (auth, RLS, headers, CORS, forms, uploads) | 🟢/🟡/🔴 | |
| 3. Infra (SSH, firewall, puertos, HTTPS, DNS) | 🟢/🟡/🔴 | |
| 4. Operación (backup probado, rollback, smoke test) | 🟢/🟡/🔴 | |
| 5. Limpieza (cuentas de prueba, artefactos, datos sintéticos) | 🟢/🟡/🔴 | |

**VEREDICTO:** 🟢 VERDE / 🟡 ÁMBAR / 🔴 ROJO

## Bloqueantes abiertos (si ROJO)

| # | Hallazgo | Bloque | Dueño | Fecha |
|---|---|---|---|---|
| 1 | | | | |

## Avisos / pendientes con condición (si ÁMBAR)

| # | Pendiente | Dueño | Fecha |
|---|---|---|---|
| 1 | | | |

## Deploy autorizado

- [ ] Sí — fecha: ______  quién: ______
- [ ] No — motivo: ______

## Notas

- Backups hechos: <ruta/archivo, fecha, restauró?>
- Rollback: <comando / versión a la que se vuelve>
- Cambios disruptivos avisados (sí/no) y OK recibido: <por quién>
