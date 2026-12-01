# PRD: mcp-appointments-crm

> **Estado**: Aprobado
> **Owner**: Kike
> **Versión**: 1.50
> **Última actualización**: 2026-11-27

---

## 1. Contexto y Problema

### 1.1 Contexto

Los pequeños y medianos negocios de servicios por turnos (médicos, veterinarios, masajistas, fisioterapeutas, peluqueros, barberos) viven de su tiempo. La administración efectiva de reservas es crítica para su facturación, pero la gran mayoría no cuenta con los recursos humanos ni económicos para contratar un administrativo dedicado, ni para adquirir e implementar sistemas de gestión costosos o complejos. El mercado ofrece SaaS verticales con precios mensuales significativos o suites genéricas que requieren consultoría e instalación profesional. Ninguno de los dos extremos resuelve la fricción real del segmento.

La convergencia de tres tendencias hace viable un nuevo enfoque: (1) agentes de IA conversacionales (como Hermes, basados en el Model Context Protocol) que pueden actuar como interfaz natural por chat, (2) binarios en Go ultraligeros y auto-contenidos, y (3) SQLite como motor embebido maduro con FTS5 nativo. La combinación elimina la necesidad de UI web/móvil y la dependencia de infraestructura de servidor de base de datos.

### 1.2 Problema

Hoy estos negocios gestionan sus reservas con agendas de papel, planillas de Excel o memorias humanas. El dolor concreto es doble:

- **Pérdida directa de ingresos por olvidos y dobles reservas**: sin recordatorios automáticos ni un canal reactivo para reprogramar, los clientes faltan a turnos que se podrían haber ocupado.
- **Falta de seguimiento del cliente**: no hay ficha, no hay historial de preferencias, no hay forma de identificar clientes fieles o de ofrecer incentivos. El cliente es anónimo después de pagar.

Cuantificación aproximada: un negocio típico pierde entre un 10% y un 20% de ingresos por no-shows no gestionados. La ficha del cliente, cuando existe, vive en la cabeza del dueño y se pierde cuando el cliente cambia de profesional o de local.

### 1.3 Solución Propuesta

Un **Servidor MCP en Go con persistencia en SQLite** que se ejecuta en la propia VPS o PC del cliente. El sistema **no tiene UI propia**; expone un conjunto de herramientas (tools) al protocolo MCP. Un agente de IA conversacional (Hermes) consume esas herramientas y actúa como la interfaz para clientes finales y administradores. El sistema es single-tenant (una DB por negocio) pero multi-staff (varios profesionales por instalación). La configuración inicial se realiza mediante prompts interactivos en el script `install.sh` (bash) con validación regex/string; un checkpoint (`setup.json.tmp`) permite resumir si el usuario cancela a mitad. El despliegue en la VPS del cliente se automatiza con un script `curl | bash` que descarga el binario, lo registra como servicio del SO e imprime al final la invocación de `backup.sh` como recordatorio (sin sugerir ningún scheduler; el scheduling queda a criterio del operador).

---

## 2. Objetivos y Métricas de Éxito

### 2.1 Objetivos (SMART)

- [ ] **O1**: Lanzar un binario MCP server en Go v1.0 que exponga al menos 12 tools funcionales (gestión de identidad, recursos, reservas, alertas, fidelización) antes del 2026-Q4.
- [ ] **O2**: Alcanzar un tiempo de instalación en una VPS Ubuntu limpia (sólo con `curl` y `bash`) inferior a 5 minutos, medido desde el wizard interactivo (que requiere una TTY real y no puede pipearse) más el deploy pineado `curl … | bash -s -- --version <tag>` hasta el log "Servidor MCP Activo".
- [ ] **O3**: Soportar al menos 50 reservas concurrentes sin colisiones ni locks visibles al usuario, con `busy_timeout=5000` y WAL activo.
- [ ] **O4**: Cero SQL injections verificable: 100% de las queries usan prepared statements; cobertura de tests sobre el repository layer superior al 80%.

### 2.2 KPIs

| Métrica | Baseline | Target | Plazo |
|---------|----------|--------|-------|
| Tools MCP expuestas | 0 | 12+ | 2026-Q4 |
| Latencia p95 en `check_availability` | TBD | < 100 ms | 2026-Q4 |
| Tiempo de instalación en VPS limpia | TBD | < 5 min | 2026-Q4 |
| Cobertura de tests del repository layer | 0% | > 80% | 2026-Q4 |
| Tamaño del binario compilado (linux/amd64) | TBD | < 25 MB | 2026-Q4 |
| `% uptime` en VPS propia del cliente | N/A | > 99% (depende del cliente) | ongoing |

---

## 3. Alcance

### 3.1 In Scope

- Binario `mcp-server` en Go que expone tools MCP vía Streamable HTTP en `127.0.0.1:3001`.
- Persistencia en SQLite (archivo local) con WAL, `busy_timeout=5000`, `foreign_keys=ON`, `synchronous=NORMAL`.
- Soporte FTS5 con triggers `AFTER INSERT/UPDATE/DELETE` para sincronización automática.
- Script `install.sh` que descarga el binario, lo registra como servicio del SO e imprime al final la invocación de `backup.sh` como recordatorio (sin sugerir ningún scheduler; el scheduling queda a criterio del operador).
- Script `scripts/backup.sh` portable (bash, sin scheduler automático) que produce un backup consistente del `.db` con `sqlite3 .backup` + gzip.
- Templates de service unit para Linux (`mcp-appointments-crm.service`) y macOS (`com.mcp.appointments.server.plist`). Para Windows **no hay template ni automatización**: solo la guía manual `setup/service/nssm-install.md` (alcance pendiente, ver §7).
- Endpoint MCP (Streamable HTTP) expuesto **únicamente** en loopback. Bind default `127.0.0.1` (IPv4); `MCP_BIND` may also be set to `::1` (IPv6) u otra dirección loopback (127.0.0.0/8). Validación acepta loopback (127.0.0.0/8 o ::1). Ver [ADR-0007](../architecture/0007-server-config.md). Puerto default `3001`. Configurable vía env vars `MCP_BIND` y `MCP_PORT`. Precedencia (mayor a menor): env vars del sistema > `~/.config/mcp-appointments-crm/.env` (o equivalente platform-native) > defaults. El binario **no hace fallback automático** de puerto. Si `MCP_BIND` no es loopback (127.0.0.0/8 o ::1), falla con error de seguridad antes de bindear. Ver [ADR-0007](../architecture/0007-server-config.md).
- Manejo de errores con mensajes semánticos en español, sin stack traces al LLM.
- Tests unitarios sobre el repository layer con `go-sqlmock`.
- Linter `golangci-lint` con defaults (errcheck, govet, ineffassign, staticcheck, unused).
- Hook pre-commit `GGA` configurado para revisar `*.go`, `*.mod`, `*.sum`.

### 3.2 Out of Scope

- UI web o aplicación móvil (la interfaz es Hermes).
- Autenticación de usuarios (el sistema corre en loopback y confía en el cliente conectado).
- HTTPS, TLS, certificados (el transporte es HTTP plano — Streamable HTTP — en loopback).
- Rate limiting HTTP (la contención de concurrencia se maneja a nivel de SQLite).
- Panel de administración web (el dueño opera vía Hermes).
- Integración directa con WhatsApp/Telegram (esos canales son responsabilidad de Hermes).
- Sincronización multi-device o cloud (single-tenant, single-install).
- Migración desde otros sistemas de reservas (no hay importador).
- App móvil nativa o PWA.

### 3.3 Asunciones

- El cliente final del producto (no del sistema, sino del dueño del negocio) tiene una VPS Linux propia o está dispuesto a contratar una (Hetzner, DigitalOcean, etc. desde $3.50/mes).
- El cliente instala y configura Hermes de forma autónoma en la misma máquina.
- Hermes soporta MCP sobre Streamable HTTP y puede configurarse para apuntar a `http://127.0.0.1:3001/mcp`.
- La base de datos SQLite cabe en una sola VPS; no se anticipa necesidad de sharding ni replicación.
- El upstream LLM que mueve Hermes es capaz de traducir los mensajes semánticos en español al lenguaje del usuario final.
- El stack Go + SQLite (vía `modernc.org/sqlite`) sigue siendo soportado por las herramientas estándar del ecosistema.

### 3.4 Approach Técnico (alto nivel)

- **Repository pattern** sobre `*sql.DB`, con una capa de repos por tabla (`clients`, `services`, `professionals`, `bookings`, etc.) que centraliza las queries con prepared statements.
- **MCP server framework**: evaluar e integrar una librería MCP para Go (oficial de `modelcontextprotocol/go-sdk` o equivalente); si no hay una estable al momento, se implementa el protocolo a mano.
- **FTS5 sync via triggers** SQL declarados en el schema, no en código Go. La fuente de verdad es la tabla relacional; el FTS es un índice derivado.
- **Binario nativo en Go 1.27.4** con `modernc.org/sqlite` (pure Go, sin CGo, sin capas de contenedor). Se distribuye como binario único cross-compiled para las plataformas del covenant (Linux/macOS × x86_64/arm64 = 4 assets de release; Windows vía WSL2 con el asset Linux desde el covenant 2026-11-01 — la matriz publicó 5 assets hasta v0.10.0, el zip de Windows ya no se produce). Binario corre como **user-level service** (sin root, sin `appuser` dedicado) bajo el usuario que invoca `install.sh`.
- **Prompts interactivos en `install.sh`** (bash) con validación regex/string por campo antes de permitir avanzar. Un checkpoint (`setup.json.tmp`) cubre la cancelación del usuario.
- **Trazabilidad de errores** con `fmt.Errorf("...: %w", err)` y mensajes semánticos en español para devolver al LLM.
- **Tradeoff principal**: usar `modernc.org/sqlite` (pure Go) a cambio de un binario ~5 MB más grande que el driver CGo. Se acepta porque simplifica el build cross-platform (no requiere toolchain C en target ni runtime de contenedor).

### 3.5 Affected Areas

- `cmd/mcp-server/` — entry point del servidor MCP.
- `internal/db/` — conexión, pragmas, schema (ya existe `database.go`). Incluye la tabla `schema_version` para tracking de versión del esquema.
- `internal/domain/` — capa de dominio (Fase 1b): `entity/` (entidades con comportamiento), `repository/` (interfaces), `service/` (reglas de negocio, p.ej. la cadena de 5 pasos de `check_availability` en §3.7.13) y `errors.go` (errores de dominio). Todos implementados y en producción. Dependencia cero de infraestructura.
- `internal/repository/` — repos por tabla con prepared statements. En refactor para implementar interfaces de `internal/domain/repository/`.
- `internal/model/` — structs de dominio originales. **Eliminado** en Fase 1b (commit `8c90861`, "P3.4 infra cleanup"): consumidores migrados a `internal/domain/entity/`.
- `internal/application/` — capa de aplicación (Fase 1b): `usecase/` (casos de uso, p.ej. `check_availability.go`) y `dto/` (objetos de transferencia). Los use cases se inyectan en los handlers MCP (Fase 2).
- `internal/auth/` — capa de autorización (Fase 0): schema `accounts`, repos y middleware `AuthMiddleware`. En producción.
- `internal/idgen/` — generador de IDs para entidades. En producción.
- `internal/config/` — configuración del servidor (bind, puerto, paths). En producción.
- `internal/validation/` — validaciones de datos por campo (regex/type/length). En producción.
- `internal/mcp/` — handlers de tools MCP, registro del server, transporte Streamable HTTP y middleware de logging/translator de auth. Implementado en Fase 2 (`feat-mcp-transport`, PRs #46/#47): `server.go`, `transport.go`, `auth_translator.go`, `logging.go`, `tools_booking.go`, `tools_profile.go`, `ports.go`, `errors.go`.
- `scripts/install.sh` — script de despliegue para VPS del cliente.
- `scripts/backup.sh` — nuevo: script bash portable de backup (usa `sqlite3 .backup` para consistencia).
- `setup/service/` — templates de user-level service unit (systemd `~/.config/systemd/user/`, launchd `~/Library/LaunchAgents/`, Task Scheduler user task) con bind a `127.0.0.1` (default, configurable vía `MCP_BIND`).
- `~/.config/mcp-appointments-crm/.env` (Linux) o equivalente platform-native (§3.5 Install Layout) — archivo de configuración opcional con `MCP_BIND` y `MCP_PORT`; generado por `install.sh` con los valores default; editable por el operador; el service unit (systemd) lo carga con `EnvironmentFile=`. Si no existe, el binario arranca con los defaults sin error.
- `openspec/changes/<fase>/specs/<capability>/` — delta specs por dominio (un spec por capability dentro de la carpeta del change). Convención: `openspec/changes/feat-db-layer/specs/business-profile/spec.md`, `bookings/spec.md`, etc.
- `openspec/changes/<fase>/` — carpetas por fase del SDD workflow.

#### Matriz de cross-compilation

> **Target del producto vs publicado hoy**: la matriz completa es el target de distribución y el
> pipeline de GoReleaser (`.goreleaser.yaml` + `.github/workflows/release.yml`) ya la produce por
> CI — cada tag `vX.Y.Z` publica los archives + `checksums.txt` (ver §7, Fase N: item entregado).
> El release publicado más reciente es **v0.15.0** (2026-11-27, minor — el asset de release shippea `scripts/uninstall.sh` junto al binario y el installer lo siembra en `$DATA_DIR/scripts/`; un reinstall ya no impone permisos sobre el directorio existente y el fallback de uninstall documentado pasa a verificado contra `checksums.txt`; detalle en el changelog 1.50). Antes: **v0.14.0** (2026-11-23, minor — la superficie MCP pasa de 25 a 27 tools y `tools/list` se filtra por rol; detalle en el changelog 1.49). Antes: **v0.13.0** (2026-11-13, minor — puerto default `3001` y endurecimiento del instalador). Este header decía **v0.12.2** hasta hoy: el commit que iba a corregirlo (`a844963`) quedó después del tag de v0.13.0, así que la deriva sobrevivió un release. Antes de eso: **v0.12.2** (2026-11-12, patch — el detector de allowlist ya no alarma en falso; anterior: v0.12.1, patch — el advisory de allowlist visible en la TUI; anterior: v0.12.0, minor — auditoría de allowlist de canal en la opción 7 + hardening de seguridad; anterior: v0.11.2, 2026-11-06, patch — hardening de persistencia: fail-closed `MCP_DB_PATH` con query string + paridad `:memory:` en `internal/db` (PR #178, issue #177); ver changelog 1.39). Antes: **v0.11.1** (2026-11-06, patch — fix de producto: `internal/db.buildDSN` emite un DSN `file:` canónico y el server arranca en mac reales, bug descubierto por el nuevo smoke macOS e2e del ciclo 1.38; ver changelog 1.38). Antes: **v0.11.0** (2026-11-04, minor — uninstall end-to-end + install hardening + framing público; changelog 1.34; **v0.10.0**: 2026-11-01, minor — Windows hardening ADR-0021, skill v1.1.1 tools-only, contract de modos WhatsApp y docs de puertos; ver changelog 1.29; **v0.9.1**: 2026-10-22, patch — `list_hours_exceptions` devuelve el carrier `{exceptions:[…]}` para satisfacer el contract root-object del cliente MCP de Hermes; PR #148; **v0.9.0**: 2026-10-22, minor — paquete B12 owner-in-chat: 25 tools `search_professionals_advanced`/`get_professional_schedules`, skill v1.1.0 dual persona, Telegram opcional/removible, fix de consola B14; **v0.8.1**: 2026-10-21, patch — fix de seed B11+OQ-5; **v0.8.0**: 2026-10-19, minor — skill de recepcionista de Hermes, vista de audit log persistida, purge-inactive con doble confirmación y hardening del dominio de reservas; ver changelog 1.23; **v0.7.0**: 2026-10-16, tools 20→23 hours-exceptions + backend del bot de ADR-0018 + hardening post-review); **v0.6.1** (2026-09-24, patch de higiene interna — PRs #102/#104, cero features); **v0.6.0** trajo la capacidad TUI Configurar Hermes; el único release armado a mano fue `v0.3.0`, antes del pipeline, que trajo
> **solo** `mcp-appointments-crm_Linux_x86_64.tar.gz` + `checksums.txt`.

| Plataforma | Archive de release (target) | Service manager | Publicado hoy |
|---|---|---|---|
| `linux/amd64` | `mcp-appointments-crm_Linux_x86_64.tar.gz` | systemd | ✅ v0.3.0 |
| `linux/arm64` | `mcp-appointments-crm_Linux_arm64.tar.gz` | systemd | ✅ desde v0.4.0 |
| `darwin/amd64` | `mcp-appointments-crm_Darwin_x86_64.tar.gz` | launchd | ✅ desde v0.4.0 |
| `darwin/arm64` | `mcp-appointments-crm_Darwin_arm64.tar.gz` | launchd | ✅ desde v0.4.0 |
| `windows/amd64` | `mcp-appointments-crm_Windows_x86_64.zip` | NSSM o Task Scheduler | ❌ asset retirado (covenant 2026-11-01: Windows = WSL2 con el asset Linux; la matriz publicaba 5 assets hasta v0.10.0 y pasa a 4 desde el release que traiga este change — `install.sh` imprime el hint WSL2 en el branch no-soportado) |

Todos los archives contienen el binario `mcp-server` (hasta v0.10.0, el zip de Windows traía `mcp-server.exe`).
Distribución: GitHub Releases + `install.sh` que detecta OS/arquitectura (`uname -s` + `uname -m`) y descarga el archive correspondiente. Los nombres canónicos de archive siguen el templating de GoReleaser (`{ProjectName}_{Os}_{Arch}`) y están fijados en [ADR-0014](../architecture/0014-release-and-deploy-workflow.md).

#### Install Layout (paths por OS)

Install **user-level** (sin root, sin `appuser` dedicado). El servicio corre bajo el usuario que invoca `install.sh`. La convención de paths sigue el XDG Base Directory spec en Linux y las convenciones nativas en macOS.

> **Nota covenant 2026-11-01:** la columna Windows de esta tabla es diseño histórico (layout nativo), **no vigente**: Windows corre el layout Linux dentro de WSL2 ([ADR-0014](../architecture/0014-release-and-deploy-workflow.md) Decision 3, superseded).

| Componente | Linux (XDG) | macOS | Windows |
|---|---|---|---|
| **Binario** | `~/.local/bin/mcp-server` | `~/.local/bin/mcp-server` | `%LOCALAPPDATA%\Programs\mcp-server\mcp-server.exe` |
| **Data** (SQLite + backups) | `~/.local/share/mcp-appointments-crm/` | `~/Library/Application Support/MCP Appointments CRM/` | `%APPDATA%\MCP Appointments CRM\` |
| **Config** (JSON del setup) | `~/.config/mcp-appointments-crm/setup/` | `~/Library/Application Support/MCP Appointments CRM/setup/` | `%APPDATA%\MCP Appointments CRM\setup\` |
| **Logs** | Journal del usuario: `journalctl --user -u mcp-appointments-crm` (el unit no escribe archivo de log) | `~/Library/Logs/MCP Appointments CRM/mcp-server.out.log` + `mcp-server.err.log` | Sólo diseño objetivo (`%LOCALAPPDATA%\MCP Appointments CRM\Logs\`) |
| **Service definition** | `~/.config/systemd/user/mcp-appointments-crm.service` | `~/Library/LaunchAgents/com.mcp.appointments.server.plist` | Task Scheduler (carpeta del usuario) |

> **Windows (columna diseñada, no implementada)**: el layout Windows de la tabla es el *diseño* del producto. Hoy **no existe path de instalación que lo materialice**: no hay script de instalación, ni flag de registro de servicio, ni template de Task Scheduler. Ver §7.
>
> **Convenciones XDG**: si `XDG_DATA_HOME`, `XDG_CONFIG_HOME` o `XDG_STATE_HOME` están definidas, se respetan como base de los paths de data/config/logs. En Linux el servicio escribe sus logs en el journal (no genera archivo de log), así que `XDG_STATE_HOME` no se usa para los logs del servicio.
>
> **24/7 en Linux**: para que el servicio user-level de systemd siga corriendo después de logout, `install.sh` ejecuta automáticamente `loginctl enable-linger <user>` (operación one-time, no afecta el login del usuario). En macOS y Windows, los user-level services/agents/tasks persisten tras logout por defecto.
>
> Los ejemplos de paths en este PRD usan los valores de Linux (XDG) como referencia canónica; para macOS y Windows, consultar la tabla anterior.

> **Convenciones de nomenclatura del modelo de datos** (alinear antes de Fase 1 db-layer):
> - La tabla de reservas se llama **`bookings`** (no `appointments`).
> - El campo de duración se llama **`duration_minutes`** (no `duration_mins`).
> - Los campos `messenger_platform` y `messenger_id` van en **`business_profile`** (canal del bot del negocio), no en `clients`.
> - Los repos Go se nombran en plural para colecciones (`BookingsRepo`) y singular para agregados (`Booking`).

### 3.6 Rollback Plan

- **Estrategia**: una vez commiteado, cada fase del SDD es revertible con `git revert <sha>` sobre el branch de feature antes de merge a `main`. Para releases ya desplegados, el servicio se puede detener con `systemctl stop mcp-appointments-crm`, restaurar el binario anterior desde un release previo, y reiniciar con `systemctl start mcp-appointments-crm`.
- **Tiempo estimado de rollback**: < 5 minutos por commit en entorno de desarrollo; < 15 minutos en VPS de cliente con el script `backup.sh` ejecutándose según la estrategia de scheduling elegida por el operador.
- **Riesgo residual si rollback falla**: la base de datos SQLite queda en un estado inconsistente con el binario. Mitigación: el backup ejecutado vía `scripts/backup.sh` (que produce `~/.local/share/mcp-appointments-crm/backups/reservas-YYYYMMDD.db.gz` en Linux, con paths análogos en macOS/Windows según §3.5) permite restaurar el `.db` a un punto anterior y volver a iniciar el servicio contra ese backup. La estrategia de scheduling queda a criterio del operador.

---

### 3.7 Modelo de Datos Relacional

> **Referencia canónica del schema.** Las migraciones y la Fase 1 (db-layer) deben
> implementar exactamente estas tablas. Cambios al schema requieren update de
> esta sección y, si son significativos, un ADR nuevo.
>
> Este modelo se alinea con `docs/SDD.md §B` con las correcciones/adiciones
> detectadas en la revisión de 2026-06-25:
>
> - `business_hours` se almacena como columna JSON dentro de `business_profile` (decisión de diseño del 2026-06-25: no justifica una tabla separada para una sola fila de config; trade-off documentado en §3.7.2).
> - `business_hours_exception` se agrega como tabla nueva para feriados, eventos y vacaciones — fechas específicas con horario diferente al semanal regular. Ver §3.7.3.
> - `business_profile` se documenta con sus campos extendidos (SDD.md lo
>   lista en otra sección).
> - `schedules` se documenta formalmente (estaba ausente del PRD).
> - `bookings` documenta explícitamente `end_datetime` y `payment_method`
>   (estaban en SDD.md pero faltantes en el PRD).
> - FTS5 sync via triggers `AFTER INSERT/UPDATE/DELETE` se documenta como
>   requisito funcional (gap conocido desde la fundación).

#### 3.7.1 `business_profile` (singleton — una sola fila por instalación)

Configuración global del negocio. Relación 1:1 con la instalación.

```sql
CREATE TABLE business_profile (
    id                          TEXT PRIMARY KEY DEFAULT 'singleton',
    name                        TEXT NOT NULL,
    industry                    TEXT,                          -- "veterinaria", "barbería", "peluquería"
    country                     TEXT,                          -- ISO 3166-1 alpha-2, ej "AR"
    address                     TEXT,
    latitude                    REAL,
    longitude                   REAL,
    cover_photo_url             TEXT,
    public_phone                TEXT,
    messenger_platform          TEXT,                          -- "whatsapp" | "telegram" | NULL
    messenger_id                TEXT,                          -- número o handle del bot del negocio
    contact_email               TEXT,
    website_url                 TEXT,
    general_description         TEXT,
    currency_code               TEXT NOT NULL DEFAULT 'ARS',   -- ISO 4217
    currency_symbol             TEXT NOT NULL DEFAULT '$',
    accepted_payment_methods    TEXT,                          -- JSON array, ej ["efectivo","tarjeta","transferencia"]
    timezone                    TEXT NOT NULL DEFAULT 'UTC',   -- IANA, ej "America/Argentina/Buenos_Aires"
    slot_interval_minutes       INTEGER NOT NULL DEFAULT 30,   -- granularidad para "find next available"
    business_hours              TEXT NOT NULL DEFAULT '{}',    -- JSON, ver §3.7.2
    created_at                  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    updated_at                  TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    CHECK (id = 'singleton')
);
```

#### 3.7.2 Formato del JSON `business_hours` (columna de `business_profile`)

El horario de atención del negocio se almacena como JSON en la columna `business_hours` de `business_profile` (decisión del 2026-06-25: no justifica una tabla separada para una sola fila de config del negocio). La estructura es un objeto con una entrada por día de la semana; un día con valor `null` significa "cerrado".

```json
{
  "monday":    { "open": "09:00", "close": "18:00" },
  "tuesday":   { "open": "09:00", "close": "18:00" },
  "wednesday": { "open": "09:00", "close": "18:00" },
  "thursday":  { "open": "09:00", "close": "18:00" },
  "friday":    { "open": "09:00", "close": "18:00" },
  "saturday":  { "open": "09:00", "close": "13:00" },
  "sunday":    null
}
```

Los horarios se expresan en formato `HH:MM` (24 horas) en la `timezone` del negocio (columna `business_profile.timezone`).

**Query de ejemplo** (¿está abierto el sábado a las 10:00?):

```sql
SELECT
  json_extract(bp.business_hours, '$.saturday.open')  AS sat_open,
  json_extract(bp.business_hours, '$.saturday.close') AS sat_close
FROM business_profile bp
WHERE bp.id = 'singleton';
```

**Trade-off documentado**: este enfoque sacrifica queries SQL directas sobre horarios a cambio de mantener el "perfil" del negocio consolidado en una sola fila (single source of truth). Es aceptable porque:
- Solo hay UNA fila de `business_profile` por instalación
- El acceso a horarios se hace con `json_extract` (que SQLite soporta nativamente)
- Cambiar de un día a otro es raro (lo hace el dueño del negocio, no en hot path)

`business_hours` siempre representa el **horario regular semanal** del negocio. Para fechas específicas con horario diferente (feriados, eventos, vacaciones), ver `business_hours_exception` en §3.7.3. Si en el futuro se necesitan patrones más complejos (ej. "todos los domingos de agosto"), se evaluará una nueva abstracción sin romper estos dos.

#### 3.7.3 `business_hours_exception`

Excepciones por fecha al horario semanal regular. Permite representar feriados, eventos especiales, vacaciones del dueño, o días con horario reducido.

```sql
CREATE TABLE business_hours_exception (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    exception_date  TEXT NOT NULL UNIQUE,        -- "2026-12-25" (ISO date, sin timezone)
    is_closed       BOOLEAN NOT NULL DEFAULT 1, -- 1=cerrado, 0=abierto con horario custom
    open_time       TEXT,                        -- "HH:MM" (sólo si is_closed=0)
    close_time      TEXT,                        -- "HH:MM" (sólo si is_closed=0)
    reason          TEXT,                        -- "Navidad", "Vacaciones del dueño", "Feriado puente"
    created_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
);

CREATE INDEX idx_business_hours_exception_date ON business_hours_exception(exception_date);
```

**Semántica de la columna `is_closed`**:
- `is_closed = 1` → el negocio está cerrado ese día. `open_time`/`close_time` son NULL.
- `is_closed = 0` → el negocio está abierto con horario custom. `open_time`/`close_time` son requeridos.

**Regla de precedencia en `check_availability`**: si existe una fila en `business_hours_exception` para la fecha solicitada, se usa esa (con `is_closed` y opcionalmente `open_time`/`close_time`). Si NO existe, se usa el JSON `business_hours` con el día de la semana. Esto se documenta en §3.7.13 Paso 3a (ver abajo).

**Sobre los feriados nacionales**: por simplicidad, esta tabla NO incluye una librería de feriados nacionales por país. El dueño del negocio carga manualmente los feriados que le importan. Si en el futuro se vuelve tedioso, se evaluará agregar una tabla `national_holidays` curada por país o una librería Go de holidays.

#### 3.7.4 `professionals`

Staff que presta servicios. Multi-staff por instalación. La entidad existía en SDD.md §B pero el PRD no documentaba sus campos; los formalizamos acá.

```sql
CREATE TABLE professionals (
    id              TEXT PRIMARY KEY,                       -- UUID v4
    name            TEXT NOT NULL,
    role_specialty  TEXT,                                   -- "Veterinario", "Barbero", "Estilista" (alineado con SDD.md §B)
    status          TEXT NOT NULL DEFAULT 'active',         -- 'active' | 'inactive'
    email           TEXT,
    phone           TEXT,
    specialties     TEXT,                                   -- JSON array de service_ids, ej ["svc-001","svc-003"]
    created_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    updated_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
);
```

`role_specialty` (string) viene de SDD.md §B para describir el rol principal; `specialties` (JSON array) es una adición que permite asociar múltiples servicios a un profesional (un veterinario puede atender "consulta" y "cirugía"). El campo `status` controla visibilidad: profesionales inactivos no aparecen en `check_availability` ni en la lista de staff.

#### 3.7.5 `schedules`

Horario semanal de cada profesional. Permite responder "¿el Profesional A trabaja hoy?". Era completamente ausente del PRD antes de esta sección; SDD.md §B la definía.

```sql
CREATE TABLE schedules (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    professional_id     TEXT NOT NULL REFERENCES professionals(id) ON DELETE CASCADE,
    day_of_week         INTEGER NOT NULL,                   -- 0=domingo, ..., 6=sábado
    start_time          TEXT NOT NULL,                      -- "HH:MM" en la timezone del negocio
    end_time            TEXT NOT NULL,                      -- "HH:MM"
    UNIQUE(professional_id, day_of_week)
);

CREATE INDEX idx_schedules_professional_day ON schedules(professional_id, day_of_week);
```

Una fila por (profesional, día). Si un profesional no tiene fila para un día, ese día no trabaja.

#### 3.7.6 `services`

Catálogo de servicios que ofrece el negocio. Cada servicio tiene duración y precio.

```sql
CREATE TABLE services (
    id              TEXT PRIMARY KEY,                       -- UUID v4
    name            TEXT NOT NULL,
    description     TEXT,                                   -- campo que faltaba documentar en el PRD; presente en SDD.md §B
    duration_minutes INTEGER NOT NULL,                      -- canónico, ver ADR-0004
    price           REAL NOT NULL,                          -- en la currency_code de business_profile
    is_active       BOOLEAN NOT NULL DEFAULT 1,
    created_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    updated_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
);
```

#### 3.7.7 `clients`

Clientes del negocio. `phone` es único porque se usa como ID del chat en WhatsApp/Telegram (alineado con SDD.md §B).

```sql
CREATE TABLE clients (
    id              TEXT PRIMARY KEY,                       -- UUID v4
    name            TEXT NOT NULL,
    phone           TEXT NOT NULL UNIQUE,                  -- ID del chat (WhatsApp/Telegram)
    email           TEXT,
    preferences     TEXT,                                   -- texto libre, ej "alergia a penicilina"
    created_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    updated_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
);
```

#### 3.7.8 `bookings`

Reservas de servicios. Tabla central del sistema. Renombrada de `appointments` (gap #10, ver ADR-0004).

```sql
CREATE TABLE bookings (
    id                  TEXT PRIMARY KEY,                   -- UUID v4
    client_id           TEXT NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
    professional_id     TEXT NOT NULL REFERENCES professionals(id) ON DELETE RESTRICT,
    service_id          TEXT NOT NULL REFERENCES services(id) ON DELETE RESTRICT,
    start_datetime      TEXT NOT NULL,                      -- ISO 8601 UTC, ej "2026-06-25T17:00:00.000Z"
    end_datetime        TEXT NOT NULL,                      -- ISO 8601 UTC, start + service.duration_minutes
    status              TEXT NOT NULL DEFAULT 'pending',    -- 'pending' | 'confirmed' | 'cancelled'
    notes               TEXT,
    payment_method      TEXT,                               -- método elegido para la cita (alineado con SDD.md §B)
    created_at          TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    updated_at          TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
);

CREATE INDEX idx_bookings_overlap
    ON bookings(professional_id, start_datetime, end_datetime);
```

**Máquina de estados de `status`**: ver §5.1 RF6. Valores permitidos `pending`, `confirmed`, `cancelled`. Transiciones documentadas ahí.

**`end_datetime`**: se almacena para optimizar queries de overlap check en `check_availability()`. Se calcula al insert/update como `start_datetime + duration_minutes` del servicio. Si el servicio cambia de duración en el futuro, las reservas existentes mantienen su `end_datetime` (consistencia histórica). Si la reserva se mueve, ambos campos se recalculan juntos.

**Overlap check** (la consulta clave de `check_availability`):

```sql
-- Devuelve 1 si hay conflicto entre (professional_id, start, end) y otra reserva no cancelada
SELECT 1
FROM bookings
WHERE professional_id = ?
  AND status != 'cancelled'
  AND start_datetime < ?     -- proposed end
  AND end_datetime   > ?     -- proposed start
LIMIT 1;
```

#### 3.7.9 `pending_alerts`

Cola de notificaciones pull-based. Hermes las consume con `get_pending_alerts()` y las marca como enviadas con `mark_alert_as_sent()` (RF7).

```sql
CREATE TABLE pending_alerts (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    type                TEXT NOT NULL,                      -- "confirmation_requested" | "reminder_24h" | "loyalty_alert"
    message             TEXT NOT NULL,                      -- texto en español, listo para enviar
    scheduled_datetime  TEXT NOT NULL,                      -- ISO 8601 UTC, cuándo debe enviarse
    status              TEXT NOT NULL DEFAULT 'pending',    -- 'pending' | 'sent' | 'cancelled'
    related_booking_id  TEXT REFERENCES bookings(id),       -- opcional, link a la reserva que origina la alerta
    created_at          TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
);

CREATE INDEX idx_pending_alerts_scheduled_status
    ON pending_alerts(scheduled_datetime, status);
```

#### 3.7.10 Tablas FTS5 (búsqueda full-text)

```sql
-- Índice full-text sobre clients.name y clients.preferences
CREATE VIRTUAL TABLE clients_fts USING fts5(
    name,
    preferences,
    content='clients',
    content_rowid='rowid'
);

-- Índice full-text sobre services.name y services.description
CREATE VIRTUAL TABLE services_fts USING fts5(
    name,
    description,
    content='services',
    content_rowid='rowid'
);
```

> **⚠️ CRÍTICO — gap conocido desde la fundación**: las tablas FTS5 con
> `content='source'` requieren triggers `AFTER INSERT / UPDATE / DELETE`
> en la tabla fuente para mantener la sincronización. **Sin los triggers,
> las búsquedas devuelven cero resultados aunque haya datos en la tabla
> fuente.** Implementación obligatoria en Fase 1 (db-layer).

```sql
-- Triggers de sync para clients_fts (naming con infix `_fts_` para
-- consistencia con el nombre de la tabla)
CREATE TRIGGER clients_fts_ai AFTER INSERT ON clients BEGIN
    INSERT INTO clients_fts(rowid, name, preferences)
    VALUES (new.rowid, new.name, new.preferences);
END;

CREATE TRIGGER clients_fts_ad AFTER DELETE ON clients BEGIN
    INSERT INTO clients_fts(clients_fts, rowid, name, preferences)
    VALUES ('delete', old.rowid, old.name, old.preferences);
END;

CREATE TRIGGER clients_fts_au AFTER UPDATE ON clients BEGIN
    INSERT INTO clients_fts(clients_fts, rowid, name, preferences)
    VALUES ('delete', old.rowid, old.name, old.preferences);
    INSERT INTO clients_fts(rowid, name, preferences)
    VALUES (new.rowid, new.name, new.preferences);
END;

-- Triggers análogos para services_fts
CREATE TRIGGER services_fts_ai AFTER INSERT ON services BEGIN
    INSERT INTO services_fts(rowid, name, description)
    VALUES (new.rowid, new.name, new.description);
END;

CREATE TRIGGER services_fts_ad AFTER DELETE ON services BEGIN
    INSERT INTO services_fts(services_fts, rowid, name, description)
    VALUES ('delete', old.rowid, old.name, old.description);
END;

CREATE TRIGGER services_fts_au AFTER UPDATE ON services BEGIN
    INSERT INTO services_fts(services_fts, rowid, name, description)
    VALUES ('delete', old.rowid, old.name, old.description);
    INSERT INTO services_fts(rowid, name, description)
    VALUES (new.rowid, new.name, new.description);
END;
```

#### 3.7.11 Resumen de índices secundarios

| Tabla | Índice | Razón |
|---|---|---|
| `schedules` | `(professional_id, day_of_week)` | "¿trabaja el Profesional A hoy?" |
| `bookings` | `(professional_id, start_datetime, end_datetime)` | Overlap check (3d) + agenda del profesional |
| `business_hours_exception` | `(exception_date)` UNIQUE | "¿hay excepción para esta fecha?" (Paso 3a de §3.7.13) |
| `pending_alerts` | `(scheduled_datetime, status)` | "¿qué alertas hay pendientes para enviar?" |
| `clients_fts` | (auto, FTS5) | `search_clients_advanced` |
| `services_fts` | (auto, FTS5) | `search_services_advanced` |

> **`professionals` no tiene tabla FTS5** (decidido en `feat-owner-chat` §8.2 D3): el catálogo son decenas de filas, así que `search_professionals_advanced` filtra en Go (substring case-insensitive sobre `name`/`role_specialty` + intersección con `specialties` vía `entity.Professional.HasSpecialty`) reutilizando el mismo validador de consulta que las búsquedas FTS5. Si el catálogo creciera, la evolución registrada (no hecha) es `professionals_fts` + triggers calcados de `services_fts`.

> **Nota sobre índices FK de `bookings`**: los FKs de `bookings` (`client_id`, `professional_id`, `service_id`) no se indexan por decisión de diseño (Decisión 9 del design de `feat-db-layer`). SQLite no requiere índices sobre FKs para integridad referencial, y los FKs de `bookings` no son hot-path de search; el overlap check usa `professional_id` + `start_datetime`/`end_datetime` (cubierto por el índice compuesto listado arriba).

#### 3.7.12 Convenciones de nombrado aplicadas

Per [ADR-0004](../architecture/0004-naming-conventions.md):

- Tabla de reservas: `bookings` (no `appointments`)
- Campo de duración: `duration_minutes` (no `duration_mins`)
- Fechas de inicio/fin: `start_datetime` / `end_datetime` (no `start_time` / `end_time`)
- Messenger fields: `messenger_platform`, `messenger_id` en `business_profile` (canal del bot del negocio, no en `clients`). Las cuentas con permisos elevados (admin, staff) se modelan en la nueva tabla `accounts` (ver §3.8).
- Repos Go: plural para colecciones (`BookingsRepo`), singular para agregados (`Booking`)

> **Convención `updated_at`**: Los repos son responsables de incluir
> `updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')` en cada `UPDATE ... SET ...`.
> **No hay triggers** que lo hagan automáticamente; el repositorio debe setearlo
> explícitamente en cada UPDATE.
>
> **Convención de timestamps**:
> - `business_profile`, `professionals`, `services`, `clients`, `bookings`: `created_at` + `updated_at` (ambas en ISO 8601 UTC, default `strftime('%Y-%m-%dT%H:%M:%fZ', 'now')`)
> - `schedules`, `business_hours_exception`: sin timestamps (configuración set-and-forget; la lógica de negocio no los necesita)
> - `pending_alerts`: `created_at` solamente; los cambios de status (`MarkAsSent`, `Cancel`) se trackean por el `status` en sí, no por un `updated_at`

---

#### 3.7.13 Flujo de Reserva End-to-End

Cuando el cliente solicita una reserva (típicamente vía Hermes, ej. "Hermes, quiero un turno con María para hoy a las 16"), el sistema ejecuta una cadena de validaciones. Cada paso tiene un mensaje semántico en español que se devuelve al LLM si falla (per coding standards: "no raw system dumps", "stack traces NEVER sent to LLM").

##### Paso 1 — Resolución de parámetros

```sql
-- service_id, name, duration_minutes
SELECT id, name, duration_minutes
FROM services
WHERE id = ? AND is_active = 1;

-- professional_id, name, status
SELECT id, name, status
FROM professionals
WHERE id = ?;
```

Si el servicio no existe o está inactivo:
`Error: el servicio '{name}' no existe o no está disponible.`

Si el profesional no existe o está inactivo:
`Error: el profesional '{name}' no está disponible.`

##### Paso 2 — Calcular `end_datetime`

```go
end_datetime = start_datetime + service.duration_minutes
```

##### Paso 3 — `check_availability()` (cadena de validaciones)

El sistema ejecuta las siguientes validaciones **en orden**. La primera que falle aborta y retorna el mensaje correspondiente.

**3a. ¿El negocio está abierto ese día?**

Primero se consulta `business_hours_exception` (excepciones por fecha). Si hay una fila para la fecha solicitada, se usa esa. Si no, se cae al JSON `business_hours` con el día de la semana.

```sql
-- 1. ¿Hay excepción para esta fecha? (feriado, evento, vacaciones)
SELECT is_closed, open_time, close_time, reason
FROM business_hours_exception
WHERE exception_date = ?;  -- "2026-12-25" (ISO date, derivado de start_datetime)

-- 2. Si no hay fila, usar el JSON de business_hours
--    (el día se pasa como string: "monday", "tuesday", etc.,
--     derivado de start_datetime en la timezone del negocio)
SELECT
  json_extract(bp.business_hours, '$.' || ? || '.open')  AS open_time,
  json_extract(bp.business_hours, '$.' || ? || '.close') AS close_time
FROM business_profile bp
WHERE bp.id = 'singleton';
```

**Lógica de aplicación**:
- Si la query 1 retorna fila con `is_closed = 1` → `Error: el negocio está cerrado el {fecha} ({reason}).`
- Si la query 1 retorna fila con `is_closed = 0` → usar `open_time`/`close_time` de la exception (horario especial para esa fecha).
- Si la query 1 NO retorna fila → usar la query 2 con el día de la semana:
  - Si `open_time IS NULL` → `Error: el negocio no abre los {día}.`

**3b. ¿El Profesional trabaja ese día?**

```sql
SELECT start_time, end_time
FROM schedules
WHERE professional_id = ? AND day_of_week = ?;
```

Si no hay fila → `Error: el Profesional {name} no trabaja los {día}.`

**3c. ¿El slot cabe dentro del horario de atención y del horario del profesional?**

```sql
-- slot_start >= max(business_open, pro_start)
-- slot_end   <= min(business_close, pro_end)
```

Si el slot empieza antes de la apertura:
`Error: el horario de atención comienza a las {open}.`

Si el slot termina después del cierre:
`Error: el servicio dura {duration} minutos pero solo quedan {remaining} antes del cierre a las {close}.`

**3d. ¿Hay overlap con otra reserva no cancelada?**

```sql
SELECT 1
FROM bookings
WHERE professional_id = ?
  AND status != 'cancelled'
  AND start_datetime < ?     -- proposed end_datetime
  AND end_datetime   > ?     -- proposed start_datetime
LIMIT 1;
```

> La comparación SQL de strings es correcta porque todos los valores `*_datetime` están normalizados como UTC ISO 8601 (orden lexicográfico = orden cronológico).

Si retorna fila → `Error: el Profesional {name} ya tiene una reserva de {existing_start} a {existing_end}.`

**3e. ¿El slot no está en el pasado?**

El repositorio parsea `start_datetime` a `time.Time` en UTC (usando `time.ParseInLocation` con la timezone del negocio) y compara con `time.Now().UTC()`. Si `startTime.Before(now)`, retorna `&SemanticError{Code: ErrCodeSlotInPast, Message: "no se puede reservar en el pasado."}`. La comparación NO se realiza vía SQL string comparison.

##### Paso 4 — `create_booking()` (INSERT atómico)

Si todas las validaciones pasan (o si el LLM decide crear la reserva directamente sin hacer `check_availability` primero), se inserta la reserva con `status='pending'` mediante un **INSERT atómico** que verifica overlap en el mismo statement:

**Asunción explícita**: si el caller (MCP handler) llama `CreateBooking`
directamente sin antes llamar `CheckAvailability`, las validaciones de 3a
(horario del negocio), 3b (profesional trabaja), 3c (slot cabe en horario)
y 3e (no en el pasado) NO se ejecutan. Solo el overlap check (3d) se ejecuta
atómicamente vía el `INSERT ... WHERE NOT EXISTS`. Esto es aceptable en
Fase 1 (loopback, single-writer) pero Fase 2+ debería mover esas
validaciones dentro de `CreateBooking` para que sean obligatorias.

```sql
INSERT INTO bookings (
    id, client_id, professional_id, service_id,
    start_datetime, end_datetime, status, notes,
    payment_method, created_at, updated_at
)
SELECT ?, ?, ?, ?, ?, ?, 'pending', ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'), strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
WHERE NOT EXISTS (
    SELECT 1 FROM bookings
    WHERE professional_id = ?
      AND status != 'cancelled'
      AND start_datetime < ?     -- proposed end_datetime
      AND end_datetime   > ?     -- proposed start_datetime
);
```

`end_datetime` se calcula en Go (Paso 2) como `endTime := startTime.Add(time.Duration(service.DurationMinutes) * time.Minute)` y se almacena como `endTime.UTC().Format("2006-01-02T15:04:05.000Z")` (ISO 8601 UTC con milisegundos). `startTime` es el resultado de cargar la timezone con `loc, err := time.LoadLocation(business_profile.timezone)` (si `err != nil`, retornar `&SemanticError{Code: ErrCodeInternal, Message: "no se pudo cargar la zona horaria 'X': ..."}`), luego parsear con `time.ParseInLocation(time.RFC3339, start_datetime, loc)` y convertir a UTC con `.UTC()`.

Si `RowsAffected() == 0`, el insert no ocurrió porque existe un overlap. El repositorio retorna `&SemanticError{Code: ErrCodeBookingOverlap, Message: "el Profesional {name} ya tiene una reserva de {a} a {b}."}`.

##### Paso 4b — `reschedule_booking` (atomic UPDATE con disambiguation)

`reschedule_booking` sigue la **misma filosofía de atomic overlap check** que `create_booking`, pero vía `UPDATE ... WHERE NOT EXISTS` en lugar de `INSERT ... WHERE NOT EXISTS`:

```sql
UPDATE bookings
SET start_datetime = ?, end_datetime = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
WHERE id = ?
  AND status != 'cancelled'
  AND NOT EXISTS (
    SELECT 1 FROM bookings
    WHERE id != ?
      AND professional_id = ?
      AND status != 'cancelled'
      AND start_datetime < ?
      AND end_datetime   > ?
  );
```

La **bypass assumption** es la misma que en `create_booking`: no se ejecutan 3a/3b/3c/3e — solo el overlap atómico (3d). Las validaciones de negocio deben correr vía `check_availability` antes de llamar a `reschedule_booking`.

**Disambiguation de `RowsAffected() == 0`**: a diferencia de `create_booking` (donde `rowsAffected==0` solo puede ser overlap), en `reschedule_booking` el resultado puede deberse a tres causas distintas:

1. **True overlap** con otra reserva no cancelada del mismo profesional → `&SemanticError{Code: ErrCodeBookingOverlap}`.
2. **Cancelación concurrente**: otro caller canceló la reserva entre el `SELECT` previo y este `UPDATE` (el `WHERE status != 'cancelled'` ya no matchea) → `&SemanticError{Code: ErrCodeInvalidInput, Message: "no se puede reprogramar una reserva cancelada"}`.
3. **Borrado concurrente**: la reserva fue borrada entre el `SELECT` y el `UPDATE` (la fila ya no existe) → `&SemanticError{Code: ErrNotFound, Message: "reprogramar reserva %s: resource not found"}`.

Para diferenciar (2) y (3) de (1), el repositorio ejecuta un `SELECT status FROM bookings WHERE id = ?` **después** del `UPDATE` cuando `rowsAffected == 0`:
- Si la fila ya no existe (sql.ErrNoRows) → caso (3) `ErrCodeNotFound`.
- Si el status es `cancelled` → caso (2) `ErrCodeInvalidInput`.
- Si el status es `pending` o `confirmed` → caso (1) `ErrCodeBookingOverlap`.

Este disambiguation pattern está implementado en `internal/repository/bookings.go` (líneas 407-430) y testeado con 3 subtests (overlap, cancelación concurrente, borrado concurrente).

##### Paso 5 — Generar alerta pendiente

```sql
INSERT INTO pending_alerts (type, message, scheduled_datetime, status,
                            related_booking_id, created_at)
VALUES ('confirmation_requested',
        'Confirmar reserva de {client_name} con {pro_name} el {start_datetime}',
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now'),
        'pending',
        ?,
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now'));
```

Hermes consumirá esta alerta con `get_pending_alerts()` y la marcará como enviada con `mark_alert_as_sent()` después de confirmar con el cliente vía WhatsApp/Telegram.

##### Mensajes semánticos — Tabla de referencia

| Validación fallida | Mensaje (español) |
|---|---|
| Negocio cerrado por excepción (feriado/evento) | `Error: el negocio está cerrado el {fecha} ({reason}).` |
| Servicio no existe | `Error: el servicio '{name}' no existe o no está disponible.` |
| Profesional no existe | `Error: el profesional '{name}' no está disponible.` |
| Negocio cerrado semanal (no hay exception pero JSON lo marca cerrado) | `Error: el negocio no abre los {día}.` |
| Profesional no trabaja ese día | `Error: el Profesional {name} no trabaja los {día}.` |
| Slot antes de la apertura | `Error: el horario de atención comienza a las {open}.` |
| Slot antes del horario del profesional (3c) | `Error: el Profesional {name} empieza a las {start}.` |
| Slot después del cierre | `Error: el servicio dura {duration} minutos pero solo quedan {remaining} antes del cierre a las {close}.` |
| Overlap con otra reserva | `Error: el Profesional {name} ya tiene una reserva de {existing_start} a {existing_end}.` |
| Slot en el pasado | `Error: no se puede reservar en el pasado.` |

---

### 3.8 Modelo de Autorización

> **Decisión arquitectónica**: ver [ADR-0009](../architecture/0009-authorization-model.md).

El sistema diferencia cuatro tipos de **caller** según quién está interactuando con el bot del negocio:

| Rol | Descripción | Tabla de identidad |
|---|---|---|
| `owner` | Único rol con permisos completos: todo lo de `admin` + las escrituras de mantenimiento (perfil del negocio, servicios, profesionales, horarios), las excepciones de horario, la lectura de cualquier registro/agenda de profesional **con** su email y teléfono (`get_professional`, `get_professional_schedules`) y la capacidad exclusiva de crear/eliminar otros admins (single-owner invariant, ver ADR-0010). | `accounts` (whitelist) |
| `admin` | Administra la operación: reservas (crear/cancelar/reprogramar/ver), alertas y reportes, con lectura **sin filtro** de todos los datos del negocio, incluidos el registro y la agenda de cualquier profesional **sin** su email/teléfono. NO puede escribir servicios/profesionales/perfil del negocio/horarios, ni gestionar excepciones de horario: 11 de las 27 tools son owner-only (ADR-0015 Decisión 2). | `accounts` (whitelist) |
| `staff` | Profesional del negocio. Acceso limitado a sus propias reservas y datos asociados (no puede ver/modificar otros profesionales). Lee su **propio** registro por chat (`get_professional`, con su email y teléfono) y su **propia** agenda (`get_professional_schedules`); un id ajeno se rechaza con un error semántico `FORBIDDEN`, nunca con `UNAUTHENTICATED` (feat-staff-self-read, issue #276). | `accounts` (whitelist) |
| `client` | Cliente final. Acceso limitado a sus propios datos (sus reservas, su perfil). NO puede ver datos de otros clientes | `clients` (implícito) |

#### 3.8.1 Por qué `accounts` solo contiene owner, admin y staff

Los clientes finales **no** tienen un entry en la tabla `accounts`. Son identificados por su `id` (phone o handle del messenger) directamente en la tabla `clients`. Esto simplifica el modelo:

- La tabla `accounts` actúa como **whitelist de permisos elevados** (owner, admin, staff). El conjunto es cerrado y pequeño.
- Si un caller no está en `accounts`, se busca en `clients`. Si está, es un `client` con acceso limitado. Si no, se rechaza con `ErrUnauthenticated`.
- Un cliente **no puede escalar a owner, admin o staff** sin un INSERT explícito en `accounts`. La base de datos enforcea este invariante vía CHECK constraints + trigger SQLite (single-owner).
- Los clientes son un conjunto abierto: cualquiera puede registrarse como cliente. No tiene sentido enumerarlos en una whitelist.

#### 3.8.2 Schema de la tabla `accounts`

```sql
CREATE TABLE accounts (
    id              TEXT PRIMARY KEY,        -- phone o handle del messenger del solicitante
    role            TEXT NOT NULL,           -- 'owner' | 'admin' | 'staff'
    display_name    TEXT,
    professional_id TEXT,                    -- FK a professionals.id, solo si role='staff'
    is_active       INTEGER NOT NULL DEFAULT 1,
    created_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    updated_at      TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
    CHECK (role IN ('owner', 'admin', 'staff')),
    CHECK ((role = 'staff' AND professional_id IS NOT NULL) OR (role IN ('admin', 'owner')))
);
```

> **Nota**: el campo `business_profile.messenger_id` (en `§3.7.1`) identifica la **cuenta del bot del negocio** (no la cuenta del admin ni la de los staff). El bot es el canal que recibe mensajes de TODAS las cuentas (admin, staff, clients) a través de WhatsApp Business / Telegram.

#### 3.8.3 Flujo de identificación del caller

Cada MCP tool call incluye un header `X-Caller-Id: <phone>`. El cliente MCP (Hermes) inyecta este header **automáticamente** desde el contexto del chat. El LLM no decide ni manipula el `caller_id` — esto es crítico para seguridad.

```
Hermes (cliente MCP)                           MCP Server
  │                                                │
  │  Tool call: create_booking(...)                │
  │  Header: X-Caller-Id: +5491155554444          │
  │  Header: X-Caller-Channel: whatsapp           │
  │ ──────────────────────────────────────────►   │
  │                                                │  Middleware de autenticación:
  │                                                │  1. Lee X-Caller-Id
  │                                                │  2. SELECT * FROM accounts WHERE id = ?
  │                                                │  3. Si no, SELECT * FROM clients WHERE id = ?
  │                                                │  4. Carga `caller` en context.Context
  │                                                │  5. Invoca el handler del tool
```

#### 3.8.4 Enforcement en 3 capas

| Capa | Dónde | Qué enforza |
|---|---|---|
| **Coarse-grained** | Middleware MCP (intercepta cada tool call) | Valida que la cuenta existe y está activa. Rechaza con `ErrUnauthenticated` si no. Rechaza con `ErrForbidden` si el caller no tiene permiso para el tool. |
| **Medium-grained** | Repositorios (cada método) | Chequea `caller.Role` desde el `context.Context` y filtra por `professional_id` o `client_id` cuando corresponde. |
| **Fine-grained** | SQL queries | `WHERE professional_id = ?` o `WHERE client_id = ?` para staff/client; sin filtro para admin/owner. |

El `caller` se propaga vía `context.Context`:

```go
type Caller struct {
    ID             string   // phone o handle
    Role           string   // "owner" | "admin" | "staff" | "client"
    ProfessionalID *string  // FK a professionals, solo si role=staff
    ClientID       *string  // FK a clients; populated if caller also exists in clients (owner/admin/staff can be clients per ADR-0011)
}

// Middleware
ctx = auth.WithCaller(ctx, caller)

// Repositorio (ejemplo de GetBooking con dynamic WHERE auth — ver §3.7.13)
func (r *BookingsRepo) GetBooking(ctx context.Context, id string) (*model.Booking, error) {
    caller, ok := auth.FromContext(ctx)
    if !ok {
        return nil, ErrUnauthenticated
    }
    query := `SELECT ... FROM bookings WHERE id = ?`
    args := []any{id}
    switch caller.Role {
    case "owner", "admin":
        // no extra filter — ven todo
    case "staff":
        if caller.ProfessionalID == nil {
            return nil, ErrUnauthenticated
        }
        query += ` AND professional_id = ?`
        args = append(args, *caller.ProfessionalID)
    case "client":
        if caller.ClientID == nil {
            return nil, ErrUnauthenticated
        }
        query += ` AND client_id = ?`
        args = append(args, *caller.ClientID)
    default:
        return nil, fmt.Errorf("rol desconocido: %s", caller.Role)
    }
    // Cross-tenant y no-existente colapsan ambos a ErrNotFound (no oracle)
    return r.queryOne(ctx, query, args...)
}
```

#### 3.8.5 Defensa contra LLM comprometido

Un LLM (Hermes) comprometido o mal configurado **no puede escalar a admin** porque:

- El `X-Caller-Id` se inyecta desde el contexto del chat, **no del LLM**. El LLM no puede falsificarlo.
- Para actuar como admin, el atacante necesitaría conocer el phone number de una cuenta whitelisted en `accounts`. El handshake inicial del bot (que identifica al caller antes de que el LLM intervenga) verifica la cuenta.
- La base de datos enforcea el invariante vía CHECK constraints: sin INSERT en `accounts`, no hay role elevado.
- Los timestamps dan trazabilidad: cada request queda loggeado con su `caller_id` para auditoría.

#### 3.8.6 Mensajes de error al LLM

| Error | Mensaje (español) |
|---|---|
| Caller no identificado (no en `accounts` ni en `clients`) | `no te reconozco. Por favor registrate primero.` |
| Caller inactivo (`is_active = 0`) | `tu cuenta está deshabilitada. Contacta al administrador.` |
| Tool no permitido para el rol | `no tienes permiso para realizar esta acción` |
| Cliente pide datos de otro cliente | `solo puedes ver tus propias reservas.` |
| Staff pide datos de otro profesional | `solo puedes ver tus propias reservas.` |

(Per coding standards: "no raw system dumps", "stack traces NEVER sent to LLM".)

#### 3.8.7 Orden de implementación

La capa de autorización se implementa como un **change SDD separado** (`feat-authorization`) **antes** de los PRs complejos de `feat-db-layer` (sobre todo antes de PR 3, que expone datos de staff y clients via `check_availability`).

**Estado al 2026-08-09:**

1. ✅ **`feat-authorization`** (Fase 0) — schema, repo (`internal/auth/`), middleware (`AuthMiddleware`), integración con el flujo MCP. Mergeado en main como PR #8 (commit `c235ed5 feat(auth): add auth primitives`).
2. ✅ **`feat-db-layer` PR 1 + PR 2** — schema de 10 tablas + 5 repos simples (`accounts`, `business_profile`, `services`, `clients`, `business_hours_exception`). Mergeado en main como PR #7 (commit `2c1ffd8 feat(db-layer): integrate PR 1 + PR 2 + feat-authorization reconciliation`).
3. ✅ **`feat-db-layer` PR 3a** — 5 repos complejos con `auth.Caller` integration (`professionals`, `schedules`, `pending_alerts`, `bookings`, `datetime` helpers + `auth_helpers`). Mergeado en main como PR #9 (commit `1fc3eb1 feat(repository): add 5 repos with auth.Caller wiring`).
4. ✅ **PR 3b `CheckAvailability`** — implementado como **use case** en lugar de método de repo: `internal/application/usecase/check_availability.go` (decisión tomada durante la Fase 1b; la cadena de 5 pasos vive en `internal/domain/service/availability.go`, §3.7.13). **Fase 1 CERRADA**.
5. ✅ **Fase 1b `clean-architecture-refactor`** — ARCHIVADA el 2026-08-09 (commit `988baeb docs(sdd): archive refactor-clean-architecture`). `internal/model/` eliminado (commit `8c90861`); capas `internal/application/{usecase,dto}` y `internal/domain/` (entity/repository/service) creadas; ADR-0013 documenta la arquitectura en capas.
6. ✅ **Deuda de auth CERRADA (2026-08-23)** — `internal/repository/clients.go` (8 métodos) y `business_hours_exception.go` (4 métodos) cableados con `auth.Caller` en `feat-repository-auth-integration` (PR #50, `5aca28d`, 7 REQ, 22 escenarios, JD 2/2 PASS, re-verify PASS 88.5%). Todos los repos de PR 2 ya tienen wiring; no queda deuda pendiente para Fase 3. Los tools MCP de Fase 2 consumen use cases de `internal/application/` (filtrado por caller), no los repos directamente.
7. ✅ **Fase 2 — handlers MCP implementados** (`feat-mcp-transport`, PRs #46/#47, archivado en `openspec/changes/archive/2026-08-19-feat-mcp-transport/`): 6 tools expuestos (`check_availability`, `create_booking`, `get_booking`, `cancel_booking`, `reschedule_booking`, `get_business_profile`), transporte Streamable HTTP en loopback, middleware de auth (`X-Caller-Id` + RBAC) y logs con `caller_role`. Verify final: 24/24 REQ, 34/34 escenarios, 276 tests, cobertura 89.7%.
8. ✅ **Fase 2+ — TUI menú operacional con seed del owner — MVP ENTREGADO (2026-09-16, ADR-0016; ver §3.8.8, RF9 y §7 Fase N):** seed del primer owner, Add Staff, Deactivate (soft delete), listados, Transfer Ownership y Add Yourself as Client. Residuales operativos trackeados en el change `feat-tui-ops-residuals`: vista de audit log persistido, normalización de day-keys `"1".."7"` vs `0..6` y sub-comando `purge-inactive` con confirmación extra.

**Nota sobre la integración de auth en repos de PR 2:** los repos de PR 1+2 fueron escritos antes de que `feat-authorization` estuviera mergeado. `services.go` se cableó en Fase 1; `clients.go` y `business_hours_exception.go` se cerraron el 2026-08-23 en `feat-repository-auth-integration` (PR #50). Todos los repos ya tienen `auth.Caller` wiring; Fase 3 ya no tiene prerequisitos pendientes.

### 3.8.8 TUI menú operacional (Fase 2+)

> Decisión arquitectónica: ver [ADR-0010](../architecture/0010-admin-tui.md).

La gestión operacional de cuentas (admin/staff/owner) se realiza vía un **sub-comando TUI menú** del binario principal: `mcp-server admin tui`. El TUI es **otro proceso** (corre en la VPS como sub-comando del binario), no un MCP tool. No usa el middleware HTTP de §3.8.3 — opera directamente contra `AccountsRepo`.

**Capacidades del TUI:**

- **Alta de staff** (`Add Staff`): el owner/admin ingresa `phone`, `display_name`, `professional_id`. Repo valida single-owner invariant si es owner, format del phone, etc.
- **Desactivar cuenta** (`Deactivate`): setea `is_active = 0`. Soft delete (preserva historia).
- **Transferir ownership** (`Transfer Ownership`): el owner actual se desactiva (`Deactivate`), después se crea un nuevo owner. Defense-in-depth: trigger SQLite rechaza 2 owners activos. Additionally, the repository layer performs a `SELECT COUNT(*) FROM accounts WHERE role='owner' AND is_active=1` pre-check before `Create` and returns `ErrConflict` if > 0. Defense-in-depth: the trigger catches it as last resort, the repo provides a clean Spanish error message.
- **Listar cuentas** (`List All`, `List Owners`, `List Admins`, `List Staff`): read-only views.
- **Audit log view** (opcional): muestra los logs recientes de cambios de cuentas.
- **Configurar Hermes** (ADR-0017, 2026-09-24): bootstrap del config de Hermes del host — merge de `~/.hermes/config.yaml` (entrada `mcp_servers.mcp-appointments` con endpoint derivado de `MCP_BIND`/`MCP_PORT` y `X-Caller-Id: "<teléfono>"` quoted), snippet fallback si el write no es posible.

**Modelo de roles operacional:**

| Rol | Puede crear | Puede desactivar | Single-owner |
|---|---|---|---|
| `owner` | Otros owners (con desactivar anterior), admins, staff | Cualquier cuenta (incluido otros owners) | N/A (es el owner) |
| `admin` | Staff (nunca owners, nunca otros admins) | Solo staff | N/A (no puede tocar owners) |
| `staff` | N/A (no es admin) | N/A (no es admin) | N/A |

**Gatekeeper de seguridad:**

- **El admin del OS** (SSH a la VPS) es el gatekeeper primario. El TUI es "internal admin tooling" que corre en la VPS; no expone nada al exterior. Sin passphrase explícita (la passphrase se puede agregar como opcional en Fase 2+ si el user quiere defense-in-depth).
- **El LLM NO puede invocar el TUI**: el TUI es un sub-comando del binario, no un tool MCP. El LLM (Hermes) solo ve los tools MCP que el middleware HTTP expone. Defense-in-depth: aunque el LLM esté comprometido, no puede escalar privilegios vía el TUI.

**Alternativas descartadas:**

- *CLI de bash con sub-comandos*: bash es menos type-safe; el TUI es más amigable. Descartado.
- *LLM hace admin CRUD*: defense-in-depth débil. El LLM comprometido puede escalar. Descartado.
- *Dashboard web*: proyecto grande (Fase 6+). El TUI es suficiente para Fase 2.

**Cambio a `accounts` (soft delete + audit log):**

- El `accounts` repo expone `Deactivate(ctx, id)` (en lugar de `Delete`) — soft delete que setea `is_active = 0`. Preserva historia; FKs siguen válidas. Hard delete solo se permite via sub-comando `purge-inactive` con confirmación extra (Fase 2+).
- `Create`, `Update` y `Deactivate` emiten audit log MUST via `*slog.Logger` estructurado con `{actor_id, target_id, target_role, ts}`. Defense-in-depth: incluso si el LLM escala, el log queda en el sistema.

**Owner/admin/staff que también son clientes del negocio (mismo phone, doble rol):**

> Decisión arquitectónica: ver [ADR-0011](../architecture/0011-owner-as-client.md).

El dueño del negocio (y el staff) son **una persona real** que probablemente consume los servicios del negocio. Ej: el dueño de la peluquería quiere cortarse el pelo ahí; la peluquera del staff también se corta en su propio salón. El modelo debe reflejar la realidad: una persona puede ser admin del sistema Y cliente del negocio, **con el mismo `phone`** (que es el `X-Caller-Id` que Hermes inyecta desde el chat context).

**Mecanismo:** el `CallerResolver` ejecuta **2 queries** cuando la cuenta existe en `accounts` y está activa:
1. `SELECT id, role, professional_id, is_active FROM accounts WHERE id = ?`
2. Si `is_active=1` → también `SELECT id FROM clients WHERE id = ?` para popular el `ClientID`

**Resultado del resolver cuando el phone está en ambos (admin + client):**

```
Caller{
    ID: "+5491100000000",           // mismo phone
    Role: "owner",                  // gana el rol elevado
    ProfessionalID: nil,
    ClientID: &"+5491100000000"     // poblado desde clients
}
```

Esto permite que el owner (o admin, o staff) use el mismo `X-Caller-Id` para:
- **Gestionar el negocio** (vía tools MCP de admin): el `Role` es "owner" → tiene full access.
- **Reservar como cliente** (vía `create_booking`, `list_my_bookings`, etc.): el `ClientID` está poblado → el repo filtra por su `client_id`.

**Defense-in-depth intacta:** el LLM NO puede falsificar `X-Caller-Id`. El owner decide explícitamente qué tool usar según el contexto. El `Role` del `Caller` (no el `ClientID`) determina los permisos.

**Setup del owner:** durante el TUI menú (Fase 2+), el owner tiene una opción "Add Yourself as Client" que crea el `client` row con su mismo phone. Idempotente. Si el owner se vuelve cliente del negocio, simplemente activa la opción.

**Alternativas descartadas:**

- *Self-service client creation en la primera reserva*: el sistema crea el `client` row cuando el admin hace su primera reserva. **Rechazado** por race conditions y por complicar el modelo (2 identidades implícitas para 1 phone).
- *Admin/staff NO pueden reservar para sí mismos*: tienen que usar otro phone. **Rechazado** por fricción operacional absurda.

### 3.8.9 Canal "Chat de Hermes" (operación local, Fase 2+)

> Decisión arquitectónica: ver [ADR-0012](../architecture/0012-hermes-chat-local.md).

Además del bot de WhatsApp/Telegram (que recibe mensajes de **todos** los usuarios — clientes, staff, admin, owner), existe un **segundo canal de comunicación**: el **Chat nativo de Hermes**. Es la interfaz local del LLM agent (terminal, IDE, OpenCode Chat, etc.) que el owner usa directamente sin pasar por el bot.

> Modelo de canales completo en [ADR-0018](../architecture/0018-communication-channels.md). Multi-user de este canal retirado 2026-09-27.

**Diferencia con el bot:**

| Aspecto | Bot (WhatsApp/Telegram) | Chat de Hermes (local) |
|---|---|---|
| Quién escribe | Cualquier persona con acceso al bot | Solo el owner (single-user assumption en la VPS) |
| Cómo se inyecta el `X-Caller-Id` | El bot lee el `from` del mensaje | El Chat lee `MCP_CALLER_ID` env var o `~/.config/mcp-appointments-crm/caller-id` |
| Gatekeeper | El bot messenger (cualquiera puede escribir) | El admin del OS (SSH a la VPS) |
| Multi-user | Sí (cualquier cliente puede escribir) | No (owner-only, ADR-0018) |
| Loopback enforcement | El bot habla con el MCP server en loopback | El Chat también (no expone el MCP al exterior) |

**Mecanismo del Chat de Hermes:**

- **El TUI menú configura el caller_id del owner** durante la primera configuración (RF9, Fase 2). El `X-Caller-Id` del owner se guarda en `~/.config/mcp-appointments-crm/caller-id` cuando el operador ejecuta `mcp-server admin tui` y confirma el phone del dueño. La fila del owner en `accounts` se crea en el mismo paso vía TUI menú.
- **El Chat de Hermes es un sub-comando del binario** (`mcp-server hermes chat`). Corre en la VPS, se conecta al MCP server en `127.0.0.1:3001`, e inyecta el `X-Caller-Id` en cada tool call.
- **Override con env var**: el owner puede exportar `MCP_CALLER_ID=+5491100001111 mcp-server hermes chat` para simular ser un cliente (debug, testing, o simular la perspectiva de un cliente).
- **Single-user (owner-only, ADR-0018)**: solo el owner usa el Chat. El staff se comunica únicamente por el canal del negocio. `MCP_CALLER_ID` queda como override de debug local del owner (simular un cliente), no como acceso de staff.

**Salida del TUI menú operacional (extensión de RF9):**

```bash
[mcp-server] Setup completado.
Tu caller_id (admin del sistema): +5491100000000
Para usar el Chat de Hermes, ejecuta:
  mcp-server hermes chat
Override de debug (owner-only, simular un cliente):
  MCP_CALLER_ID=+5491100001111 mcp-server hermes chat
```

**Defense-in-depth intacta:**
- El gatekeeper es el **admin del OS** (SSH a la VPS). El Chat corre en la VPS; no expone nada al exterior.
- El LLM (Hermes) **no puede falsificar** el `MCP_CALLER_ID` — la env var se lee del shell del owner, no del LLM.
- Loopback enforcement: el MCP server sigue en `127.0.0.1:3001`. El Chat de Hermes también es loopback.
- El owner decide explícitamente qué tool usar según el contexto (gestionar vs reservar como cliente).

**Alternativas descartadas:**

- *Hermes local en la laptop del owner* (sin SSH a la VPS): requeriría exponer el MCP al exterior o un SSH tunnel; viola loopback. **Rechazado**.
- *Single-user mode con caller_id hardcodeado* (sin override): inflexible, no soporta debug/testing. **Rechazado**.
- *El Chat pregunta el caller_id al iniciar* (sin config): fricción cada vez que abre el Chat. **Rechazado** (la config se hace una vez en el TUI menú).

### 3.8.10 Modelo de canales de comunicación (ADR-0018)

Modelo de canales **congelado el 2026-09-27**; las decisiones completas viven en [ADR-0018](../architecture/0018-communication-channels.md). El canal no otorga rol: el rol siempre sale de `accounts`/`clients`.

| # | Canal | Alcance | Identidad de emisor |
|---|-------|---------|---------------------|
| 1 | **Canal del negocio** (un único número; WhatsApp primario, Telegram alternativo — `CHECK` ya vigente en schema) | Clientes, profesionales y owner escriben **al número del negocio** desde su propio teléfono y leen la misma conversación | Per-sender: el gateway lee el `from` → inyecta `X-Caller-Id` → `CallerResolver` resuelve `accounts → clients → desconocido` y aplica el rol |
| 2 | **SSH + `mcp-server hermes chat`** | **Owner-only**; el gatekeeper es el login del OS (SSH) | Prefill de `X-Caller-Id` desde la TUI (ADR-0017); `MCP_CALLER_ID` es solo override de debug local del owner |
| 3 | **Bot privado de Telegram (owner-only)** | **Owner-only** por allowlist limitada al chat del owner; emisores fuera de la allowlist se rechazan **en el gateway**, antes de llegar al server | Inyección **estática** del teléfono real del owner desde la config del server — Telegram no expone teléfonos a bots (solo user id anónimo), así que no hay resolución per-sender |

**Reglas:**

- **Auto-registro de desconocido**: un teléfono que escribe por primera vez al canal del negocio se auto-registra como `client` vía `get_or_create_client` (self-service). Hoy el server responde **401** a teléfonos desconocidos: el gap es requisito explícito del change del bot.
- **Staff sin canales no-mensajería**: el **multi-user staff de ADR-0012 queda retirado**; el staff se comunica únicamente por el canal del negocio.
- **Loopback invariante**: todos los canales hablan con el MCP server estrictamente por `127.0.0.1:3001`.

Referencia completa: [ADR-0018](../architecture/0018-communication-channels.md).

---

## 4. Usuarios y Personas

### 4.1 Personas

| Persona | Necesidad principal | Frecuencia de uso |
|---------|---------------------|-------------------|
| Dueño del negocio (admin) | Configurar el sistema, ver reportes, gestionar staff, agregar servicios, recibir avisos | Diaria |
| Profesional/Staff (peluquero, médico, etc.) | Ver su agenda del día, reprogramar excepciones, agregar notas a una reserva | Diaria |
| Cliente final (vía Hermes/WhatsApp) | Consultar disponibilidad, reservar, cancelar, reprogramar, recibir recordatorios | Esporádica |
| Soporte técnico (Kike o tercerizado) | Conectarse por SSH a la VPS del cliente para diagnosticar, actualizar, restaurar | Mensual o ante incidentes |

### 4.2 User Stories de Alto Nivel

- Como **dueño del negocio**, quiero **agregar un nuevo servicio con su precio y duración hablando con Hermes**, para **no tener que meterme en un panel web**.
- Como **dueño del negocio**, quiero **preguntarle a Hermes quiénes son mis clientes más fieles este mes**, para **ofrecerles un descuento y fidelizarlos**.
- Como **profesional**, quiero **ver mi agenda de mañana y agregar una nota a una reserva**, para **prepararme con contexto del cliente**.
- Como **cliente final**, quiero **pedirle a Hermes un turno disponible con María para el jueves a las 16**, para **no tener que llamar por teléfono**.
- Como **cliente final**, quiero **recibir un recordatorio 24 hs antes de mi turno**, para **no olvidarme y poder reprogramar si no puedo ir**.
- Como **soporte técnico**, quiero **poder conectarme por SSH a la VPS del cliente y detener/iniciar el servicio**, para **aplicar updates o restaurar backups sin pedirle nada al cliente**.

---

## 5. Requerimientos

### 5.1 Requerimientos Funcionales (RF)

**RF1: Configuración inicial del negocio vía prompts inline en `install.sh`**
- **Descripción**: El sistema debe capturar los datos de `business_profile`, `professionals` iniciales y `services` iniciales a través de prompts interactivos en `install.sh` (bash + `read -p` + regex), con validación por campo antes de permitir avanzar. La salida son archivos JSON en `~/.config/mcp-appointments-crm/setup/` (Linux) o su equivalente platform-native según §3.5. Si el usuario cancela (`Ctrl+C`) a mitad del ingreso, el script guarda un checkpoint `setup.json.tmp` que permite resumir al re-correr `install.sh`.
- **Prioridad**: Must
- **Criterios de Aceptación** (formato Gherkin):
  - [x] Dado que el usuario ejecuta `install.sh` por primera vez, cuando completa todos los prompts, entonces el sistema genera `setup_business.json`, `setup_staff.json` y `setup_services.json` válidos en `~/.config/mcp-appointments-crm/setup/`, y elimina `setup.json.tmp`.
  - [x] Dado que el usuario ingresa un email con formato inválido en `contact_email`, cuando intenta avanzar, entonces `install.sh` muestra un error de validación y vuelve a pedir el campo (loop de reintentos) sin avanzar.
  - [x] Dado que el usuario cancela (`Ctrl+C`) el setup a mitad del ingreso, cuando re-ejecuta `install.sh`, el sistema detecta `setup.json.tmp` y le ofrece: (R)esumir desde el último checkpoint, (S)tart over, o (Q)uit. Si elige R, los campos ya completados no se vuelven a preguntar.
  - [x] Dado que los 3 JSONs de setup existen y la base está fresca (`business_profile.name == ''`), cuando el servidor arranca por primera vez, entonces siembra perfil + profesionales + agendas + servicios en una única transacción (mapeo `business_hours` día-nombre → claves `"1".."7"`); en arranques siguientes la importación se omite (issue #71, PRs #72/#73/#74, 2026-09-11).

**RF2: Exposición de identidad del negocio vía MCP**
- **Descripción**: El sistema debe exponer los tools `get_business_profile()` y `update_business_profile(fields...)` que leen y modifican la tabla `business_profile` a través del protocolo MCP.
- **Prioridad**: Must
- **Estado**: `get_business_profile()` implementado en Fase 2 (PR #47, `internal/mcp/tools_profile.go` + use case `GetBusinessProfile`). `update_business_profile` implementado en Fase N (owner-only, merge parcial: solo se aplican los campos enviados; ver [ADR-0015](../architecture/0015-hermes-operational-maintenance.md)).
- **Criterios de Aceptación**:
  - [ ] Dado que el primer inicio del servicio terminó exitosamente, cuando Hermes invoca `get_business_profile()`, entonces el sistema retorna un JSON con todos los campos del negocio actual.
  - [ ] Dado que Hermes invoca `update_business_profile({"public_phone": "+5491112345678"})`, cuando la operación es exitosa, entonces el sistema retorna `OK` y el nuevo teléfono queda persistido.
  - [ ] Dado que Hermes invoca `update_business_profile` con un campo que no existe en la tabla, cuando el sistema intenta aplicarlo, entonces retorna un mensaje semántico `Error: campo desconocido 'foo'. Campos válidos: ...`.

**RF3: Búsqueda de clientes y servicios con FTS5**
- **Descripción**: El sistema debe exponer `search_clients_advanced(query_text)` y `search_services_advanced(query_text)` que ejecutan consultas contra las tablas virtuales FTS5 (`clients_fts`, `services_fts`). **Ampliado (`feat-owner-chat` S7a)**: expone también `search_professionals_advanced(query_text?, service_id?)`, el catálogo activo de profesionales con filtro por servicio y **sin** FTS5 (filtra en Go; ver la nota de índices de §3.7.11), legible por cualquier caller autenticado porque el flujo conversacional de reserva lo necesita. `role_specialty` es texto libre y nunca clave de filtrado.
- **Prioridad**: Must
- **Criterios de Aceptación**:
  - [ ] Dado que existen 100 clientes y al menos 3 tienen "alergia" en `preferences`, cuando Hermes invoca `search_clients_advanced("alergia")`, entonces el sistema retorna los 3 clientes relevantes ordenados por rank FTS5.
  - [ ] Dado que `clients_fts` está sincronizado vía triggers, cuando un cliente se inserta o actualiza en `clients`, entonces la fila correspondiente en `clients_fts` se crea o actualiza automáticamente sin código Go adicional.
  - [ ] Dado que `query_text` contiene caracteres especiales de FTS5 (paréntesis, comillas), cuando Hermes invoca la búsqueda, entonces el sistema escapa los caracteres y retorna resultados válidos o un mensaje semántico claro, nunca un error de SQL.
  - [ ] Dado un `service_id` con profesionales que lo declaran en `specialties`, cuando Hermes invoca `search_professionals_advanced({"service_id": "<id>"})`, entonces el sistema retorna **sólo** esos profesionales activos (sin `email`/`phone` en el wire); si nadie lo declara, retorna `{"results": []}` y **nunca** el catálogo entero.

**RF4: Gestión de profesionales, servicios y horarios**
- **Descripción**: El sistema debe exponer `add_professional()`, `add_service()` y `set_professional_schedule()` que crean registros en las tablas correspondientes.
- **Prioridad**: Must
- **Criterios de Aceptación**:
  - [ ] Dado que Hermes invoca `add_service({"name": "Corte de pelo", "duration_minutes": 30, "price": 5000})`, cuando la operación es exitosa, entonces el servicio queda persistido y su fila se inserta automáticamente en `services_fts`.
  - [ ] Dado que Hermes invoca `set_professional_schedule()` con un `day_of_week` fuera de `0..6`, cuando el sistema valida, entonces retorna `Error: day_of_week debe estar entre 0 (Domingo) y 6 (Sábado)`.

**RF5: Gestión de la ficha del cliente (CRM ligero)**
- **Descripción**: El sistema debe exponer `get_or_create_client()`, `update_client_preferences()` y `get_client_history()` para mantener y consultar la ficha del cliente.
- **Prioridad**: Must
- **Criterios de Aceptación**:
  - [ ] Dado que un cliente con `phone=+5491112345678` ya existe, cuando Hermes invoca `get_or_create_client({"phone": "+5491112345678", "name": "Juan"})`, entonces el sistema retorna el cliente existente sin crear duplicado.
  - [ ] Dado que un cliente tiene 5 reservas previas, cuando Hermes invoca `get_client_history(client_id)`, entonces el sistema retorna las 5 reservas ordenadas por `start_datetime` descendente.

**RF6: Ciclo de vida de reservas**
- **Descripción**: El sistema debe exponer `check_availability()`, `create_booking()`, `cancel_booking()` y `reschedule_booking()` con validación de reglas de negocio.
- **Prioridad**: Must
- **Estado**: Implementado en Fase 2 (PR #47, `internal/mcp/tools_booking.go`): `check_availability`, `create_booking`, `get_booking`, `cancel_booking`, `reschedule_booking`. La validación de la cadena de 5 pasos vive en `internal/domain/service/availability.go` + `slot_context.go` (ver §3.7.13).
- **Criterios de Aceptación**:
  > **Nota sobre el flujo de reserva**: per la decisión arquitectónica D1
  > (atomic INSERT, design.md Decisión 11), `create_booking` ejecuta
  > **únicamente** el check de overlap atómico (Paso 4 §3.7.13). Las validaciones
  > de horario del negocio (3a), horario del profesional (3b), slot dentro del
  > horario (3c) y no-en-el-pasado (3e) se ejecutan vía `check_availability`.
  > Esta separación es intencional y documentada en el design; mover las
  > validaciones dentro de `create_booking` queda para Fase 2+. Los criterios
  > de aceptación a continuación reflejan este flujo.
  - [ ] Dado que el profesional X tiene horario Lunes 9-18 y hay una reserva de 10:00 a 11:00, cuando Hermes invoca `check_availability(professional_id=X, start=10:30)`, entonces el sistema retorna `false` y un mensaje `Error: el Profesional {name} ya tiene una reserva de {existing_start} a {existing_end}.`.
  - [ ] Dado que el profesional X no trabaja los domingos, cuando Hermes invoca `check_availability` con `start_datetime` en domingo, entonces el sistema retorna `Error: el Profesional {name} no trabaja los {día}.`. Tras la confirmación, `create_booking` ejecuta el INSERT atómico (Paso 4 §3.7.13) y el registro se crea o falla con overlap.
  - [ ] Dado que se cancela una reserva, cuando la operación es exitosa, entonces la fila se marca con `status='cancelled'` (no se borra) y el slot queda libre para `check_availability`.

> **Máquina de estados de `bookings.status`**: valores permitidos `pending`, `confirmed`, `cancelled`. Transiciones válidas: `pending → confirmed`, `confirmed → cancelled`, `pending → cancelled`. No se permiten transiciones inválidas (ej. `cancelled → confirmed`, `cancelled → pending`); si el LLM las pide, el sistema retorna `Error: transición de estado inválida de {from} a {to}`.

**RF7: Sistema de alertas pendientes (pull-based)**
- **Descripción**: El sistema debe mantener una tabla `pending_alerts` con notificaciones generadas por la lógica de negocio. Hermes las consume con `get_pending_alerts()` y las marca como enviadas con `mark_alert_as_sent()`.
- **Prioridad**: Should
- **Criterios de Aceptación**:
  - [ ] Dado que se creó una reserva para mañana a las 10:00, cuando el sistema evalúa las alertas pendientes, entonces existe una `pending_alert` con `type='reminder_24h'`, `scheduled_datetime=24h antes` y `status='pending'`.
  - [ ] Dado que Hermes consume la alerta y llama `mark_alert_as_sent(alert_id)`, cuando la operación es exitosa, entonces la fila tiene `status='sent'`.

**RF8: Reporte de fidelización (CRM intelligence)**
- **Descripción**: El sistema debe exponer `get_loyalty_report(period)` que devuelve los clientes más frecuentes en el período solicitado.
- **Prioridad**: Should
- **Criterios de Aceptación**:
  - [ ] Dado que hay 50 clientes con al menos una reserva en el último mes, cuando Hermes invoca `get_loyalty_report("last_month")`, entonces el sistema retorna el Top N de clientes ordenados por cantidad de reservas descendente, junto con su `client_id`, `name`, `phone` y `booking_count`.

**RF9: Despliegue automatizado con `install.sh` y seed del owner vía TUI menú**
- **Descripción**: El sistema debe proveer un script `install.sh` ejecutable vía `curl | bash` que instala el binario, lo registra como servicio del SO e imprime al final la invocación de `backup.sh` como recordatorio (sin sugerir ningún scheduler; el scheduling queda a criterio del operador). **Además, el sistema debe proveer un mecanismo para crear el primer owner** (single-owner invariant, §3.8.7). **Este mecanismo es el TUI menú operacional (Fase 2)**, no el script `install.sh`. El TUI captura el `X-Caller-Id` del dueño (phone del messenger del admin, E.164 subset: 4-15 dígitos con `+` opcional — verificado en la instalación; el handle alfanumérico no es una identidad válida de owner) y crea el INSERT inicial en `accounts` con `role='owner'`, `is_active=1`, `display_name='Owner'`. El owner se crea con el phone que el admin ingresa (validado por regex); si el owner ya existe, se verifica que sigue activo y se omite el INSERT.
- **Prioridad**: Must, Fase 2 (el seed del owner se hace vía TUI menu en Fase 2, no durante install)
- **Criterios de Aceptación**:
  - [ ] Dado que el script se ejecuta en una VPS Ubuntu limpia (sólo con `curl` y `bash`), cuando termina exitosamente, entonces el servicio `mcp-appointments-crm` está activo (`systemctl is-active` o equivalente) y el log final imprime `http://127.0.0.1:3001/mcp` y el log final imprime la invocación de `backup.sh` como recordatorio, sin sugerir `crontab` ni ningún otro scheduler.
  - [ ] Dado que el script se ejecuta sin los archivos JSON de `setup/`, cuando el sistema valida los prerrequisitos, entonces imprime `Error: faltan archivos de setup: setup_business.json setup_staff.json setup_services.json` y termina con exit code 1 sin instalar el binario ni registrar el servicio.
  - [ ] Dado que el script terminó exitosamente, cuando el operador revisa la salida, entonces encuentra la invocación de `backup.sh` lista para replicar, pero **no** un snippet de `crontab` ni de ningún scheduler: `install.sh` no configura ni sugiere ninguna tarea periódica (el scheduling queda a criterio del operador).
  - [ ] Dado que el operador revisa la salida de `install.sh`, entonces el log final incluye un bloque estático en español titulado `Herramientas recomendadas:` que nombra herramientas opcionales (ej. `jq`, `sqlite3`, `ufw`, `hermes doctor`) **sin detectar su presencia ni imprimir comandos de instalación**, y sin ejecutar ninguna instalación (ver [ADR-0005](../architecture/0005-optional-external-tools.md)).
  - [ ] **Nuevo**: Dado que el operador ejecuta `mcp-server admin tui` en una VPS con la tabla `accounts` vacía, cuando confirma el phone del dueño, entonces se crea el owner vía `AccountsRepo.Create` con `role='owner'`, `is_active=1`, `display_name` capturado del prompt, y el `X-Caller-Id` se guarda en `~/.config/mcp-appointments-crm/caller-id` para uso del chat local (ADR-0012). Si el owner ya existe (segunda corrida), se verifica que sigue activo y se omite el INSERT con un mensaje `Owner ya existe: <phone>`.
  - [ ] **Nuevo**: Dado que el owner fue creado vía TUI menú, cuando el admin opera el sistema, el LLM (Hermes) recibe el `X-Caller-Id` del owner desde el contexto del chat y el middleware lo resuelve correctamente a `Caller{Role: "owner"}` con `ErrUnauthenticated = nil`.

> **Nota**: los criterios Gherkin de §5.1 se traducen a `scenarios` en el delta spec
> (`openspec/changes/<fase>/specs/<domain>/spec.md`) usando el formato
> `### Requirement: <nombre>` + `#### Scenario: <nombre>`. La prioridad
> `[Must | Should | Could | Won't]` se mapea a palabras clave RFC 2119
> (MUST / SHOULD / MAY) en el spec.

### 5.2 Requerimientos No Funcionales (RNF)

| Categoría | Requerimiento | Métrica / Target |
|-----------|---------------|------------------|
| Concurrencia SQLite | Múltiples readers + 1 writer concurrentes desde tools MCP | WAL + `busy_timeout=5000`; 0 colisiones en pruebas de carga con 50 goroutines |
| Latencia | Latencia del endpoint `check_availability` | p95 < 100 ms en VPS con 2 vCPU / 2 GB RAM |
| Tamaño binario | Tamaño del binario compilado (linux/amd64) | < 25 MB con `modernc.org/sqlite` |
| Portabilidad | Debe correr en Linux/amd64, Linux/arm64 y macOS/amd64, macOS/arm64 | Compilación cross-platform verificada en CI |
| Disponibilidad | El servicio debe reiniciarse automáticamente ante crash | Unit de systemd con `Restart=on-failure` + `RestartSec=5` (equivalente launchd `KeepAlive=true`) |
| Mantenibilidad | Cobertura de tests sobre el repository layer | > 80% con `go test -cover` |
| Seguridad | 100% de queries con prepared statements | Linter custom o test de auditoría que falle si hay concatenación |
| Seguridad | Puerto expuesto solo en loopback; bind y puerto configurables vía env vars + `.env` | Doble capa: bind a `127.0.0.1` (IPv4) o `::1` (IPv6) (default, configurable vía `MCP_BIND` con validación de loopback 127.0.0.0/8 o ::1) + validación de loopback al arranque del propio binario (el systemd unit no incluye `IPAddressAllow`; ver ADR-0007). Puerto default `3001` configurable vía `MCP_PORT`. Precedencia: env vars > `~/.config/mcp-appointments-crm/.env` > defaults. Ver ADR-0007. |
| Configurabilidad | Bind y puerto sin recompilar | `MCP_BIND` (default `127.0.0.1`) y `MCP_PORT` (default `3001`) vía env vars del sistema o archivo `.env` en el config dir |
| Seguridad | Servicio corre sin root | User-level systemd (`~/.config/systemd/user/`), launchd `LaunchAgents/`, Task Scheduler user task. No se crea `appuser` dedicado. |
| Seguridad | Permisos de directorio restrictivos al crear el path del SQLite | `os.MkdirAll(dir, 0750)` en `internal/db/database.go` |
| Observabilidad | Logs estructurados en stdout (JSON) | `slog` de Go stdlib; nivel configurable vía env var |
| Resiliencia | Backup del archivo SQLite | Script `scripts/backup.sh` portable (bash) que el operador puede schedular con la herramienta que prefiera (cron, systemd timer, launchd, Task Scheduler, o solución del proveedor de VPS) |

---

## 6. Restricciones Técnicas

### 6.1 Stack Técnico

- **Backend**: Go 1.27.4 (binario `mcp-server`)
- **Base de Datos**: SQLite vía `modernc.org/sqlite` v1.53+ (pure Go, sin CGo) con FTS5 nativo
- **MCP**: Protocolo MCP (Streamable HTTP, spec 2025-11-25) en `http://127.0.0.1:3001/mcp` (loopback por default; bind y puerto configurables vía `MCP_BIND` + `MCP_PORT` — ver ADR-0007)
- **Infraestructura**: binarios nativos en la VPS/PC del cliente, gestionados por el service manager del SO
- **Build**: `go build -o /dev/null ./...`, `go test -v -race ./...`, `golangci-lint run ./...`
- **Distribución**: Script `install.sh` descargable vía `curl | bash` desde GitHub

### 6.2 Integraciones Externas

| Sistema | Tipo | Propósito | Criticidad |
|---------|------|-----------|------------|
| Hermes (agente IA) | MCP over Streamable HTTP | Interfaz conversacional con clientes y admin | Bloqueante |
| LLM (OpenAI, Anthropic, local, etc.) | API HTTP (vía Hermes) | Cerebro del agente; lo configura el cliente | Bloqueante (depende de Hermes) |
| WhatsApp / Telegram | API HTTP (vía Hermes) | Canal de mensajería con clientes finales | Importante |
| GitHub Releases | HTTPS | Descarga del binario y del `install.sh` | Bloqueante |

### 6.3 Compliance y Seguridad

- **Regulaciones aplicables**: ninguna explícita. El sistema maneja datos personales (PII) del cliente final (nombre, teléfono, email, preferencias) y datos de negocio, por lo que el dueño del negocio es responsable de cumplir las regulaciones locales (Ley 25.326 de Protección de Datos Personales en Argentina, GDPR si aplica, etc.). El sistema **no está certificado para manejar PCI-DSS ni datos financieros regulados** más allá de los precios de los servicios.
- **Datos sensibles manejados**: PII (nombre, teléfono, email, preferencias del cliente), historial de reservas, datos de negocio.
- **Controles de seguridad requeridos**: prepared statements (100%), puerto loopback estricto, **bind validado contra loopback al arranque** (rechaza `0.0.0.0` y otras interfaces públicas antes de bindear), servicio user-level sin root, validación regex/string en prompts de install.sh, mensajes semánticos sin stack traces al LLM, HTTPS para descarga del `install.sh` desde GitHub.

---

## 7. Roadmap y Fases

> **Regla**: 1 fase = 1 SDD (openspec/changes/<nombre-de-la-fase>/).

### Fase 1: db-layer (Estimación: M)

**Objetivo**: sentar las bases de persistencia con repository pattern, prepared statements, FTS5 sync via triggers y tests con `go-sqlmock`.

**Entregables**:
- `internal/db/database.go` reescrito: 11 tablas (10 de dominio PRD §3.7 + `schema_version`) + 6 triggers FTS5 + 4 índices secundarios
- `internal/db/database_test.go` (integración FTS con SQLite en memoria)
- `internal/model/` (8 archivos: 1 struct por tabla de dominio)
- `internal/repository/errors.go` (sentinels + `SemanticError{Code, Message, Cause}`)
- `internal/repository/{business_profile,business_hours_exception,clients,services,professionals,schedules,bookings,pending_alerts}.go` (8 `*_Repo.go`)
- Tests con `go-sqlmock` cubriendo >80% del repository
- Índices secundarios en `bookings (professional_id, start_datetime, end_datetime)` y `pending_alerts (scheduled_datetime, status)`

**Definition of Done**:
- [ ] Todos los métodos del repository usan prepared statements (verificable con `grep`/`go vet` o test de auditoría)
- [ ] Insertar/actualizar/borrar en `clients` refleja automáticamente en `clients_fts`
- [ ] Insertar/actualizar/borrar en `services` refleja automáticamente en `services_fts`
- [ ] Cobertura de tests > 80%
- [ ] `go test -v -race ./...` pasa
- [ ] `golangci-lint run ./...` pasa
- [ ] Aprobado en code review + pasa CI

**Estado al 2026-08-09 (Fase 1 CERRADA):**

- ✅ **PR 1 + PR 2** (foundation: schema 10-tablas + 8 models + sentinels + FTS5 integration test + 4 repos simples) — mergeados en main como parte de PR #7 (commit `2c1ffd8`).
- ✅ **PR 3a** (4 repos complejos con `auth.Caller` integration: `Professionals`, `Schedules`, `PendingAlerts`, `Bookings` + `datetime` helpers) — mergeado en main como PR #9 (commit `1fc3eb1`).
- ✅ **PR 3b** — `CheckAvailability` implementado como **use case** en Fase 1b: `internal/application/usecase/check_availability.go`.

**Stats finales de Fase 1** (medidas al cierre, 2026-08-09):
- 10 repos implementados (todos, incluido `CheckAvailability` como use case en `internal/application/usecase/check_availability.go`)
- Cobertura real medida en el cierre: `internal/repository` 87.6%, `internal/domain` 100%, `internal/application/usecase` 83.4%, `internal/auth` 86.2%, `internal/domain/entity` 97.0%, `internal/domain/service` 88.3%
- PRs mergeados: PR #7 (foundation + 4 repos simples), PR #9 (5 repos complejos); Fase 1b completada en PRs #37–#45
- Fase 1 cerrada y archivada en `openspec/changes/archive/2026-07-29-feat-db-layer/`; Fase 1b archivada en `openspec/changes/archive/2026-08-05-refactor-clean-architecture/`

**Siguiente**: Fase 1b (clean-architecture-refactor) — **ARCHIVADA** el 2026-08-09 (commit `988baeb`). 4 sub-fases completadas (~2000 LOC), `internal/model/` eliminado, ADR-0013 registra la arquitectura en capas. Ver `openspec/changes/refactor/clean-architecture/`. **Fase 2 (mcp-server-core / feat-mcp-transport) — CERRADA** el 2026-08-19 (PRs #46/#47, archive `openspec/changes/archive/2026-08-19-feat-mcp-transport/`). **Fase 3 (mcp-server-advanced) — CERRADA** el 2026-09-02 (PRs #51–#54, 11 tools). **Fase 4 (install.sh prompts) — CERRADA** el 2026-09-04 (PRs #55/#57/#58, archive `openspec/changes/archive/2026-09-04-feat-install-prompts/`). **Fase 5 (install-and-service) — CERRADA** el 2026-09-06 (PRs #62/#66/#67/#68, 29 REQs, archive `openspec/changes/archive/2026-09-06-feat-install-and-service/`). **Siguiente: Fase N (soporte y mejoras, ongoing)**.

### Fase 1b: clean-architecture-refactor (Estimación: M)

**Objetivo**: refactor incremental hacia Clean/Hexagonal Architecture sin cambiar el comportamiento del sistema ni el modelo de datos. Extraer una capa de dominio (`internal/domain/`) con entidades con comportamiento, interfaces de repositorio y errores de dominio; una capa de aplicación (`internal/application/`) con use cases y DTOs; y migrar los repositorios existentes a implementar las interfaces de dominio.

**Motivación**: la Fase 1 (db-layer) creó repositorios sólidos pero con lógica de negocio mezclada en infraestructura. La refactor permite testear reglas de negocio sin sqlmock, desacoplar el dominio del SQL, y preparar el terreno para que Fase 2 (mcp-server) consuma use cases en lugar de repos directos.

**Entregables** (4 sub-fases, 7 PRs, ~2000 LOC):
- **P1 Domain** (additive): `internal/domain/entity/` (9 entidades con métodos), `internal/domain/repository/` (9 interfaces), `internal/domain/service/availability.go`, `internal/domain/errors.go`
- **P2 Application** (additive): `internal/application/usecase/` (5 use cases), `internal/application/dto/` (5 DTOs)
- **P3 Refactor repos** (modifica): repos implementan interfaces de dominio, lógica de negocio movida a dominio, `internal/model/` eliminado
- **P4 DI wiring**: `cmd/mcp-server/main.go` con inyección manual

**Definition of Done**:
- [ ] `internal/domain/` tiene zero dependencias de infraestructura (`grep -r 'database/sql' internal/domain/` vacío)
- [ ] Todos los repos implementan interfaces de dominio (`var _ domain.XxxRepository = (*Impl)(nil)`)
- [ ] `go test -race ./...` pasa en cada commit
- [ ] `internal/model/` eliminado (consumidores migrados a `internal/domain/entity/`)
- [ ] `internal/repository/errors.go` y `auth_helpers.go` eliminados (contenido migrado)

> **Nota**: esta refactor es transparente para el modelo de datos, los tools MCP y el producto. El roadmap de producto (Fase 2→5) no cambia.

### Fase 2: mcp-server-core (Estimación: L)

**Objetivo**: levantar el servidor MCP, registrar el primer set de tools, exponerlos vía Streamable HTTP en `127.0.0.1:3001`. **Además, integrar la capa de `auth` (incluye el middleware HTTP con el header `X-Caller-Id`)** y el **TUI menú operacional** (sub-comando `mcp-server admin tui` para gestión de cuentas admin/staff/owner — ver §3.8.8). Los use cases de `internal/application/` se inyectan directamente en los handlers MCP.

**Entregables**:
- `cmd/mcp-server/main.go` con DI: construye repos concretos, los inyecta en use cases, los use cases se inyectan en handlers MCP
- `internal/mcp/server.go` con registro de tools y middleware de `auth.AuthMiddleware.Wrap(...)` aplicado al `http.ServeMux`
- Implementación de tools RF2, RF4, RF5, RF6 (mínimo viable: identidad, recursos, ficha de cliente, ciclo de reservas). Cada tool recibe un use case por constructor, no un repo directamente. Cada tool se registra con `RequiredRoles` (e.g., `create_professional` requiere `admin` o `owner`).
- **`cmd/mcp-server/admin_tui.go`**: sub-comando TUI menú que opera directamente sobre `AccountsRepo` desde el binario principal (no es un binario separado). No es un MCP tool; es otro proceso. **Nota de scope**: el TUI es opcional en Fase 2 (puede ser un follow-up si el alcance se vuelve grande). El MVP de Fase 2 puede enfocarse en el middleware de auth.
- Templates de user-level service unit (systemd `~/.config/systemd/user/`, launchd `~/Library/LaunchAgents/`, Task Scheduler user task) con bind a `127.0.0.1` (default, configurable vía `MCP_BIND`)

> **Decisión de transporte MCP (2026-08-09, IMPLEMENTADA)**: transportar MCP vía go-sdk v1.2.0 Streamable HTTP (`NewStreamableHTTPHandler` con `Stateless` + `JSONResponse`); fallback **Plan B**: implementación manual JSON-RPC. El change SDD `feat-mcp-transport` se ejecutó y se archivó en `openspec/changes/archive/2026-08-19-feat-mcp-transport/` (PRs #46/#47).

**Definition of Done**:
- [ ] 6+ tools MCP registrados y funcionales
- [ ] Endpoint Streamable HTTP responde en `http://127.0.0.1:3001/mcp` (o en el bind/puerto configurado vía `MCP_BIND`/`MCP_PORT`/`.env`)
- [ ] El servicio corre bajo el usuario que invoca `install.sh` (verificable con `systemctl --user show mcp-appointments-crm -p User` o `ps -o user= -p $(pgrep mcp-server)`)
- [ ] El puerto 3001 NO es accesible desde la red del host (`curl 192.168.x.x:3001` falla)
- [ ] Todos los errores lógicos retornan mensajes en español, sin stack traces
- [ ] `go test -v -race ./...` pasa
- [ ] Todos los handlers MCP consumen use cases, no repos directos (verificable: ningún handler importa `internal/repository/`)
- [ ] Documentación breve en `docs/` sobre cómo conectar Hermes

**Estado al 2026-08-20 (Fase 2 CERRADA — `feat-mcp-transport`):**

- ✅ **Transporte Streamable HTTP** con go-sdk (spec 2025-11-25) en loopback `127.0.0.1:3001` — PR #46 (skeleton SSE loopback + config/healthz/shutdown, commit `98d7be3`) + PR #47 (tools de bookings y CRM sobre Streamable HTTP, commit `bb86228`).
- ✅ **6 tools MCP** registrados: `check_availability`, `create_booking`, `get_booking`, `cancel_booking`, `reschedule_booking`, `get_business_profile` (RF2 parcial + RF6 completo; los handlers consumen use cases de `internal/application/`, nunca repos directos).
- ✅ **Auth integrada**: `X-Caller-Id` + RBAC por tool vía `auth.AuthMiddleware.Wrap`, logs estructurados con `caller_role` (REQ-MT-011, incluye 403 con rol real — follow-up S-1).
- ✅ **DI en `cmd/mcp-server/main.go`**: 6 use cases inyectados; `jsonrpcAuthTranslator` traduce error JSON-RPC → HTTP (401/403/500 semánticos en español).
- ✅ **Verify final**: 24/24 REQ, 34/34 escenarios COMPLIANT; 276 tests / 915 subtests, 0 race; cobertura 89.7% (2026-08-19).
- ✅ **Follow-ups S-1..S-4 cerrados** (PR #48, 2026-08-20): 403 loguea `caller_role` real; `statusRecorder.Flush()` y `ResolveSlotContext` al 100% de cobertura; fixture de overlap alineado con el template real del dominio.
- ⏳ **Pendientes de Fase 2** (no bloquean el cierre): TUI menú operacional `mcp-server admin tui` (opcional en Fase 2, ver §3.8.8), templates de user-level service unit (`setup/service/`, Fase 5), documentación de conexión de Hermes (`docs/installation.md`, Fase 5), tool `update_business_profile` (RF2 parcial).

### Fase 3: mcp-server-advanced (Estimación: M)

**Objetivo**: incorporar las capacidades que diferencian al producto: búsqueda FTS5, alertas pull-based y reporte de fidelización.

**Entregables**:
- Tools `search_clients_advanced`, `search_services_advanced` (RF3)
- Tools `get_pending_alerts`, `mark_alert_as_sent` (RF7)
- Tool `get_loyalty_report` (RF8)
- Lógica de generación de alertas al crear/cancelar/reprogramar reservas
- Tests de integración con SQLite real (no mock) para FTS5 y alerts

**Definition of Done**:
- [x] Las búsquedas FTS5 retornan resultados ordenados por rank
- [x] Las alertas se generan automáticamente al crear una reserva
- [x] El reporte de fidelización retorna el Top N correcto con datos agregados
- [x] `go test -v -race ./...` pasa

**Estado al 2026-09-02 (Fase 3 CERRADA — `feat-mcp-server-advanced`):**
- ✅ PR #51 search FTS (caller-scoped), PR #52 alert lifecycle (pending-only), PR #53 loyalty report (AggregateByClient + period/top_n), PR #54 wiring & E2E (tools/list 11 + RBAC + docs) — 4 PRs stacked-to-main, archivados en `openspec/changes/archive/2026-09-02-feat-mcp-server-advanced/` (16/16 tasks, verify PASS 1/1 43/43, 327 tests, 0 race).
- ✅ 11 tools: check_availability, create_booking, get_booking, cancel_booking, reschedule_booking, get_business_profile, search_clients_advanced, search_services_advanced, get_pending_alerts, mark_alert_as_sent, get_loyalty_report (REQ-MT-005/015, REQ-PA-LIFE-001/CANCEL-002, REQ-BK-AGG-001, REQ-LR-001..004)
- ✅ No DDL, no migration, allowlist pinned confirmation_requested

### Fase 4: install.sh con prompts interactivos (Estimación: S)

**Objetivo**: extender `install.sh` con prompts interactivos para configurar `business_profile`, `professionals` iniciales y `services` iniciales, con validación por campo y checkpoint para cancelación. Sin binario TUI separado (el TUI es Fase 2+).

**Entregables**:
- `install.sh` con bloque de prompts (read -p + regex validation)
- Lógica de checkpoint en `~/.config/mcp-appointments-crm/setup.json.tmp` (escritura tras cada respuesta válida; lectura + oferta de resume en re-run)
- Finalización atómica: 3 JSONs en `~/.config/mcp-appointments-crm/setup/` (business, staff, services) + borrado de `setup.json.tmp`
- Cobertura de tests para `install.sh` (bats, shunit2, o equivalente)

**Definition of Done**:
- [x] `install.sh` guía al usuario paso a paso con prompts y validación
- [x] Cada campo valida antes de permitir avanzar (regex para email, formato `HH:MM` para horarios, coordenadas geográficas, IANA timezone, etc.)
- [x] Si el usuario cancela (`Ctrl+C`) a mitad, el último checkpoint queda en `setup.json.tmp`; re-ejecutar `install.sh` detecta el checkpoint y ofrece [R]esume / [S]tart over / [Q]uit
- [x] Al finalizar, los 3 JSON están en `~/.config/mcp-appointments-crm/setup/` con schema válido, y `setup.json.tmp` se borra
- [x] Tests de los 3 escenarios: fresh install, cancel + resume, cancel + start-over pasan

**Fase 4 CERRADA** el 2026-09-04 — `feat-install-prompts` ejecutado y archivado (PR #55 PR1 skeleton+validators, PR #57 PR2a store+checkpoint+business, PR #58 PR2b hours/staff/services+finalize+resume, `openspec/changes/archive/2026-09-04-feat-install-prompts/`): 18 campos business + hours/staff/services con validación por campo, checkpoint tras cada respuesta válida, R/S/Q con revalidación D6, finalización ordenada (3 JSONs → validación → borrado checkpoint), 36 tests (23 E2E + 13 unit), receipts RDD quemados (`review-9b0da603ae3811e9`, `review-530fca658173ac13`).

### Fase 5: install-and-service (Estimación: S)

**Objetivo**: script de despliegue automatizado para la VPS del cliente + script de backup portable + documentación de instalación.

**Entregables**:
- `scripts/install.sh` ejecutable vía `curl | bash`
- Verificación de prerrequisitos (JSON existen, OS soportado)
- Descarga del binario correcto según OS/arquitectura desde GitHub Releases
- Registro del binario como user-level service: `~/.config/systemd/user/mcp-appointments-crm.service` (Linux), `~/Library/LaunchAgents/com.mcp.appointments.server.plist` (macOS), Task Scheduler user task (Windows)
- Impresión al final de `install.sh` de la invocación de `backup.sh` (sin auto-configurar ni sugerir ningún scheduler; el operador decide cómo agendarlo)
- Lista informativa al final del log (`Herramientas recomendadas:`) que nombra herramientas opcionales (ej. `jq`, `sqlite3`, `ufw`, `hermes doctor`) sin detectar su presencia ni imprimir comandos de instalación; **nunca ejecuta la instalación** (ver [ADR-0005](../architecture/0005-optional-external-tools.md))
- `scripts/backup.sh` portable (bash, sin scheduler) disponible en el repo y en el release
- Ejecución de `loginctl enable-linger <user>` (sólo en Linux) para que el servicio user-level siga corriendo tras logout
- Log final con el endpoint `http://127.0.0.1:3001/mcp`
- `docs/installation.md` con el manual de uso del script
- `docs/maintenance.md` con el manual de soporte anual

**Definition of Done**:
- [x] En una máquina **Linux x86_64**, el flujo validado — wizard interactivo en una TTY real seguido de `curl -fsSL <url> | bash -s -- --version v0.3.0` — deja el sistema corriendo en < 5 minutos *(verificado en la VM HomeLab, demo v0.3.0 del 2026-09-10; el wizard no puede pipearse)*
- [ ] En **macOS 13+** el mismo one-liner deja el sistema corriendo en < 5 minutos — **pendiente**: el asset `Darwin` se publica desde v0.4.0 y el camino macOS de `install.sh` está implementado, pero el flujo end-to-end no fue verificado en una máquina real de ese SO. **Windows: resuelto por covenant 2026-11-01 = WSL2** (Linux path; el zip de `Windows` se publicó v0.4.0–v0.10.0 y ya no se produce, [ADR-0014](../architecture/0014-release-and-deploy-workflow.md) Decision 3 superseded)
- [x] El script `backup.sh` está disponible en el repo y en el release, y produce un `.gz` ejecutándose manualmente con `./scripts/backup.sh`
- [x] El script falla con mensaje claro si los JSON no existen
- [x] Manual de instalación en español, paso a paso

**Estado al 2026-09-06 (Fase 5 CERRADA — `feat-install-and-service`):**
- ✅ PR #62 binary `--version` flag (REQ-BVER, RDD `review-5cb3536d01cf8d90` burned)
- ✅ PR #66 service templates + `backup.sh` portable (REQ-SU/BKP, RDD `review-6e2718fcf31c0a15` burned tras corrección R3-ENVFILE-BRITTLE)
- ✅ PR #67 deploy pipeline + tests size:exception (REQ-INS, RDD `review-7bfbec8848afefe4` burned tras correcciones CRITICAL-1 + 4 findings + R3-001)
- ✅ PR #68 `docs/installation.md` + `docs/maintenance.md` en español (REQ-IDOC, readback estructural)
- ✅ 29/29 REQs, verify PASS_WITH_BLOCKER → bloqueante resuelto, archivados en `openspec/changes/archive/2026-09-06-feat-install-and-service/`

### Fase N: soporte y mejoras (ongoing)

**Objetivo**: mantener el sistema actualizado, agregar features reportadas por los primeros clientes, optimizar performance.

**Backlog pendiente declarado (verificado en demo 2026-09-10)**:
- ✅ **TUI identidad + seed del owner — MVP ENTREGADO (2026-09-16)** (§3.8.8 / RF9 / ADR-0010; alcance en [ADR-0016](../architecture/0016-admin-tui-scope.md)) — entry point `mcp-server admin tui`: el wizard de seed del primer owner crea la fila en `accounts` (teléfono validado + display name) y escribe `~/.config/mcp-appointments-crm/caller-id` (`0600`, override `MCP_CONFIG_DIR`), así que el alta de cuentas ya no requiere SQL manual. Capacidades de ADR-0016 Decision 1 entregadas: Add Staff con picker de profesional, Deactivate (soft delete), listados read-only (todas / por rol), Transfer Ownership y Add Yourself as Client. Presentación Bubble Tea con TTY y flujo de consola equivalente sin TTY (pipe/CI). Non-goal explícito vigente: no edita perfil, servicios ni horarios/agendas (eso es mantenimiento por Hermes, [ADR-0015](../architecture/0015-hermes-operational-maintenance.md)). Deferidos por decisión del owner (2026-09-16): vista de audit log persistido (hoy el audit es solo `slog`) y normalización de day-keys `"1".."7"` vs `0..6` ([ADR-0016 Decision 3.4](../architecture/0016-admin-tui-scope.md) / follow-up).
- ✅ **Setup import wizard → DB RESUELTO (2026-09-11)** — `feat-setup-import` (PRs #72/#73/#74, issue #71 cerrado): el servidor siembra `reservas.db` desde los 3 JSONs en el primer arranque (transacción única, guard `name==''`); arranques siguientes son no-op. Archive `openspec/changes/archive/2026-09-11-feat-setup-import/`.
- ✅ **GoReleaser + releases por CI — ENTREGADO (2026-09-18)** — `.goreleaser.yaml` + `.github/workflows/release.yml` (GoReleaser `v2.18.2`, trigger `push: tags: ['v*']`, `permissions: contents: write`) reemplazan el empaquetado y la publicación manuales: cada tag `vX.Y.Z` cross-compila la matriz de plataformas (`CGO_ENABLED=0`, ldflags sobre `internal/buildinfo.Version`) y publica los archives + `checksums.txt` (5 assets hasta v0.10.0 incluido el zip de Windows; **4 assets Unix desde el covenant 2026-11-01** — `windows` retirado de la matriz, T1 de `feat-install-scope-uninstall`) en GitHub Releases, sin subida manual. El contrato de contenido del asset se mantiene (binario + `scripts/backup.sh` + los 2 templates de servicio) y se verificó localmente con `goreleaser check` + `goreleaser release --snapshot --clean --skip=publish`. El único release armado a mano sigue siendo `v0.3.0` (`Linux_x86_64` + `checksums.txt`; la primera subida manual del 2026-09-10 fue reemplazada ~1 h después).
- ✅ **TUI Configurar Hermes — ENTREGADO (2026-09-24)** ([ADR-0017](../architecture/0017-hermes-config-tui.md); issue #97, PR #98, merge `c0fdba3`; release v0.6.0) — nueva opción de la TUI (Bubble Tea y consola, opción 7) que bootstrap-ea el config de Hermes sin YAML manual: merge de la entrada `mcp_servers.mcp-appointments` en `~/.hermes/config.yaml` preservando toda clave ajena, header `X-Caller-Id` SIEMPRE entre comillas con `+` (YAML 1.1 parsea `+54…` sin comillas como entero), endpoint derivado de `MCP_BIND`/`MCP_PORT` con validación de bind, teléfono prefillado desde el owner activo, write atómico y snippet de fallback para hosts sin TUI. Depende de `gopkg.in/yaml.v3`. Cierra el hallazgo del smoke de v0.4.0 y el riesgo R5.
- ✅ **Micro-debt agregado — ENTREGADO (2026-09-23/24)** (PR #96, issue #95; PR #100, issue #99): validación estricta de day keys/HH:MM con mensajes pluralizados, fix de slots que cruzan medianoche, hardening del clasificador FK 1811, telemetría de startup derivada del wiring, cobertura de integración (denegación admin + input inválido por el mux real), plumbing del signal context en la CLI, handler unauth cacheado, bootstrap de Hermes lazy y superficie tipada de `HermesDocument`.
- ✅ **Bot de messenger del negocio — WhatsApp con identidad por emisor — ENTREGADO server-side (2026-10-08, PRs #107/#108/#109/#110)** (Fase 2+; decisión de producto 2026-09-18, refinada 2026-09-26) — **Server-side entregado**: auto-registro `register_client` (#107/#108), contrato de ubicación `maps_url` derivado + `geo:` URI (#109) y campos Telegram owner-bot en la opción 7 de la TUI (#110); el protocolo del lado Hermes queda documentado en [`docs/gateway-contract.md`](gateway-contract.md). El canal de producción es el número de WhatsApp del negocio: el bot lee el `from` de cada mensaje y lo inyecta como `X-Caller-Id` (per-sender identity, PRD §3.8.9), y el RBAC existente aplica solo el rol correcto: el Owner (su phone real en `accounts` vía Transfer Ownership) puede pedir cambios al negocio/servicios/horarios; cualquier phone sin fila en `accounts` cae a rol client (self-service de sus reservas). **La sesión de WhatsApp de Hermes se abre SIEMPRE con el número del negocio (`business_profile.messenger_id`)** — los emisores se resuelven por su JID entrante contra la cadena accounts → `clients.phone` → desconocido, idéntica en ambos escenarios de conexión:
  - **Escenario A — owner n° ≠ n° negocio**: el owner escribe al número del negocio desde su número personal; su JID entrante resuelve como owner naturalmente (caso simétrico y limpio).
  - **Escenario B — owner n° = n° negocio (decisión de producto 2026-09-26: SOPORTADO)** — negocios mono-línea que solo tienen un número: el owner usa el **self-chat** de WhatsApp ("Message yourself", JID propio) como canal de mantenimiento owner. El spec debe tratar el self-chat como sender válido con rol resuelto por `accounts`, y declarar explícitamente este escenario (la sesión es del mismo número que la cuenta del owner).
  **Contrato de ubicación (decisión de producto 2026-09-26)** — el owner carga/corrige la ubicación del negocio por chat en sus dos formas naturales, y el cliente puede recibirla de vuelta:
  - **Map → texto**: el owner comparte el **pin/attachment de ubicación** de WhatsApp; el gateway/agent de Hermes extrae lat/long del mensaje y llama `update_business_profile` (nuestro MCP solo recibe números normalizados por diseño de capas — el parsing de attachments es responsabilidad de la plataforma mensajería). Fallback textual si el attachment no se puede parsear: pedirle las coordenadas al owner por chat.
  - **Texto → mapa**: las respuestas al cliente derivan de coords: `get_business_profile` debe exponer además un **`maps_url` derivado** (`https://maps.google.com/?q=lat,long`) junto a lat/long, listo para que el bot envíe el link/ubicación sin aritmética propia.
  - Opcional del design: aceptar **`geo:` URI** (RFC 5870, `geo:lat,long`) como input alternativo de `update_business_profile` — estándar con parseo trivial, cómodo para el agent.
  - **Prerrequisito del contrato — RESUELTO (2026-09-30, feature F-4 clear-null)**: `update_business_profile` ya des-carga campos — `null` explícito en `latitude`/`longitude` limpia la coordenada almacenada (la clave ausente conserva el valor; un payload null-only es un update válido). El owner ya puede corregir un pin mal cargado sin sobreescribirlo; prerrequisito del spec del bot desbloqueado. Implementación: `UnmarshalJSON` custom en el handler MCP (marcadores de presencia unexported, wire schema sin cambios) + flags de clear en el DTO/usecase; sin cambios de repo ni schema.
  Estado hoy (2026-10-08): el **server-side está ENTREGADO** — auto-registro de desconocidos (`register_client`, PRs #107/#108), contrato de ubicación (`maps_url` derivado + `geo:` URI, #109) y los campos Telegram owner-bot en la opción 7 de la TUI (#110); el protocolo del lado Hermes queda documentado en [`docs/gateway-contract.md`](gateway-contract.md). Quedan pasos de operador/producción: (1) implementar el gateway con inyección per-sender `X-Caller-Id` y el loop 401 → registrar → reintentar según `docs/gateway-contract.md`; (2) Transfer Ownership del owner demo (`+5491100000000`) al phone real del dueño (paso de TUI, soportado hoy); (3) actualizar `messenger_platform` a `whatsapp` en el perfil. RBAC server-side entregado y probado (tools owner-only doble enforcement).
  **Modelo de canales congelado (2026-09-27, ADR-0018)**: un único número del negocio (WhatsApp primario, Telegram alternativo; escenarios A/B + self-chat arriba); identidad per-sender por el número del negocio para clientes, profesionales y owner; fuera del número del negocio solo el owner tiene canales: SSH hermes chat (single-user; multi-user staff de ADR-0012 retirado) y bot privado de Telegram owner-only (allowlist del chat del owner, inyección estática del teléfono real del owner desde la config del server — Telegram no expone teléfonos a bots). Requisitos nuevos que el spec del bot debe cerrar: auto-registro del desconocido como client vía get_or_create_client (hoy el server responde 401 a teléfonos desconocidos) y request_contact en Telegram para resolver el emisor (sin teléfono expuesto). Ver ADR-0018 para la cadena de resolución completa.
- **Instalación y soporte Windows** (Fase 2+; non-goal declarado en Fase 5) — no existe path de instalación: faltan el script de instalación (`scripts/install.ps1` o equivalente), el flag `mcp-server --register-service`, el template de servicio (Task Scheduler XML o NSSM) y la documentación de soporte. Lo único disponible hoy es la guía manual `setup/service/nssm-install.md` (sin validar en CI). Ver [ADR-0014](../architecture/0014-release-and-deploy-workflow.md) Decision 3.
- **Desinstalación limpia — `scripts/uninstall.sh`** ✅ **ENTREGADO 2026-11-04** (T2 — PR #166; T3/T4 docs — issue #167) — (detectado 2026-09-24 preparando el smoke from-zero de v0.6.1, así era la limpieza manual guiada: servicio systemd/launchd, binario, DB `-wal/-shm` + JSONs de `setup/`, entrada `mcp_servers.mcp-appointments` en `~/.hermes/config.yaml`, salidas de `backup.sh`, timers residuales). El script revierte lo que `install.sh` siembra (servicio + binario + datos + setup + entrada de Hermes) con `--dry-run` por defecto, ejecución gated por `--apply`, verificación de ausencia al terminar, y preservación por defecto de la data del negocio y los backups del operador (`--purge-data --yes` con doble gate + fail-closed de runtime vivo). El desacople del config de Hermes tiene hermano Go (`RemoveHermesServer`, byte-clean, molde S11). Docs de operación: `installation.md § Desinstalación` + README.
- Asimetría de day-keys `business_hours` (`"1"`..`"7"`, lunes=1) vs `schedules.day_of_week` (`0`..`6`, domingo=0) — normalizar en un único punto de traducción, con tests (restricción de diseño, ver [ADR-0016](../architecture/0016-admin-tui-scope.md)).
- ✅ **Tools Hermes de mantenimiento de datos operativos — ENTREGADO (Fase N)** (perfil, servicios, profesionales, horarios/agendas; ver [ADR-0015](../architecture/0015-hermes-operational-maintenance.md)) — 8 tools MCP owner-only (`update_business_profile`, `create_service`, `update_service`, `delete_service`, `create_professional`, `update_professional`, `upsert_schedule`, `delete_schedule`); la superficie MCP pasa de 11 a 19 tools. Hermes ya puede modificar los datos que el install siembra en el primer arranque, así que el mantenimiento de perfil/servicios/profesionales/horarios ya no requiere SQL manual. RBAC owner para el MVP; admin parcial queda diferido. Alcance negativo vigente: no gestiona cuentas (eso es la TUI, [ADR-0016](../architecture/0016-admin-tui-scope.md)).
- ✅ **Tools Hermes de excepciones de horario (feriados/días especiales) — ENTREGADO (Fase N)** (PRD §3.7.3 / §3.7.13 Paso 3a; decisión de producto 2026-10-11) — 3 tools MCP owner-only (`create_hours_exception`, `delete_hours_exception`, `list_hours_exceptions`); la superficie MCP pasa de 20 a 23 tools (aprobado por el owner 2026-10-11, OQ-1). Hermes ya puede registrar/eliminar las fechas en las que el horario semanal no aplica (feriados, vacaciones, ventanas reducidas) sin SQL manual, y la excepción gobierna de inmediato `check_availability`/`create_booking`/`reschedule_booking` porque esa cadena ya consumía `BusinessHoursExceptionRepo.Get` (sin cambio de read path). RBAC owner a doble capa (ToolRBAC + `RequireRole(owner)` en cada use case); las excepciones son business-wide (sin scope por profesional: la tabla no tiene `professional_id`). No hay tool de update: la tabla es inmutable por diseño, editar = borrar + crear. `created_at` queda fuera del wire (PRD §513, OQ-3).
- ✅ **Tools Hermes de lectura de profesionales — ENTREGADO (Fase N, `feat-owner-chat` S7a)** — 1 tool MCP read `search_professionals_advanced` (`{query_text?, service_id?}` → `{results:[{id, name, role_specialty?, specialties[]}]}`): la superficie MCP pasa de 23 a 24 tools. Cierra el read-gap del booking flow conversacional (el agente no podía resolver qué profesional hace qué servicio y ofrecía todos: Romina apareció para un corte cuando sólo trabaja lavado). Legible por **cualquier caller autenticado** (cliente incluido) y por eso **sin PII** en el wire (sin `email`/`phone`); filtro `service_id` fail-closed por `entity.Professional.HasSpecialty` (specialties vacío ⇒ `[]`, nunca el catálogo) y match textual en Go porque `professionals` no tiene tabla FTS5. RBAC: sin entrada en `ToolRBAC`, sólo `auth.RequireAuthenticated` en el use case. Puerto nuevo `ProfessionalsRepo.FindAllActive` (sin scoping de caller, porque `FindActive` recorta al staff a su propia fila).
- ✅ **Tool Hermes de lectura de agendas — ENTREGADO (Fase N, `feat-owner-chat` S7b)** — 1 tool MCP read `get_professional_schedules` (`{professional_id}` → `{professional:{id, name, status}, schedules:[{id, day_of_week, start_time, end_time}]}`): la superficie MCP pasa de 24 a 25 tools. Cierra el read-gap que el doc-first había registrado (L4): el doble gate conversacional de `delete_schedule` puede ahora **resolver y verificar** la agenda que va a borrar en vez de repetir el par profesional+día declarado por el owner. **Owner-only a doble capa** (`ToolRBAC{owner}` en el composition root + `auth.RequireRole(RoleOwner)` en el use case, molde `delete_schedule`), a diferencia del read de S7a que sí consume el cliente. Tres casos distinguidos: id inexistente ⇒ error semántico `NOT_FOUND`; profesional existente sin franjas ⇒ `schedules: []`; con franjas ⇒ lista ordenada por `day_of_week` (0=domingo..6=sábado). Los profesionales **inactivos se devuelven con su `status`** (el gate necesita saber contra quién confirma); el wire no expone datos de clientes ni de reservas. Puerto nuevo `SchedulesRepo.FindByProfessional` (semana ordenada, `ErrNotFound` ≠ lista vacía, porque el adaptador sólo existía para el par profesional+día).
- Picker de profesional en `Add Staff` — el operador no conoce los UUID que genera el seeder — + prefill del teléfono desde `professionals.phone`.
- `purge-inactive` de cuentas desactivadas (Fase 2+, con confirmación extra en la TUI).
- Resolver el bootstrap del auth-context de la TUI (restricción de diseño, no feature): cada mutación de `AccountsRepo` exige `auth.RequireRole` desde el `ctx` y la TUI no pasa por el middleware HTTP, así que el primer owner es un huevo-y-gallina que el design del SDD debe cerrar.
- ✅ Entry-point fijado (2026-09-13): binario `mcp-server`, invocación `mcp-server admin tui` (y futuro `mcp-server hermes chat`). Docs vivos alineados; ADR-0010/ADR-0016 actualizados.
- ✅ **RESUELTO** — Cerrar el gap de edición post-install: los tools Hermes de mantenimiento (arriba) cubren los cambios de perfil/servicios/profesionales/horarios, así que ya no requieren SQL manual.

**Orden de ejecución sugerido** (por dependencia): 1º TUI identidad + owner seed ✅ (2026-09-16); 2º tools Hermes de mantenimiento ✅ (2026-09-17); 3º GoReleaser + releases por CI ✅ (2026-09-18); 4º TUI Configurar Hermes ✅ (2026-09-24); 5º smoke from-zero en VM contra v0.6.1 ✅ (2026-09-26, wizard + deploy pineado por README + seed TUI + opción 7 + sweep 8 familias tools + Telegram real; bitácora en demo-plan con hallazgos F-1/F-2/F-3); `scripts/uninstall.sh` ✅ (2026-11-04, T2 PR #166 + docs issue #167) — pendiente: transición a producción, bot WhatsApp per-sender (con escenarios A/B + self-chat, ver arriba).

**Entregables**:
- Releases regulares con changelog
- Respuesta a issues de GitHub en < 48 hs hábiles
- Backups verificados periódicamente

**Definition of Done**:
- [ ] CI pasa en cada release
- [ ] Changelog actualizado
- [ ] Backups probados (restore en staging) cada 3 meses

---

## 8. Riesgos y Dependencias

### 8.1 Riesgos

| # | Riesgo | Probabilidad | Impacto | Mitigación |
|---|--------|--------------|---------|------------|
| R1 | El ecosistema MCP para Go no tiene una librería estable al momento de iniciar Fase 2 | Media | Alto | Plan B: implementar el protocolo MCP a mano sobre el stdlib (es JSON-RPC sobre HTTP, no es complejo). Empezar a evaluar a partir de Fase 1. |
| R2 | `modernc.org/sqlite` introduce un overhead de performance vs. `mattn/go-sqlite3` (CGo) | Media | Bajo | Benchmark en Fase 1. Si el overhead es > 30%, reevaluar y considerar migrar a CGo con `CGO_ENABLED=1`. |
| R3 | El script `curl | bash` es vector de ataque si alguien compromete el repo o el dominio | Baja | Alto | Servir el script siempre por HTTPS desde GitHub. Documentar la verificación de integridad (checksum) en el manual de instalación. |
| R4 | Concurrencia real (50+ requests simultáneos) genera locks visibles al LLM | Media | Alto | WAL + `busy_timeout=5000` configurado desde Fase 1. Pruebas de carga antes de Fase 3. Mensajes semánticos claros cuando busy_timeout expira. |
| R5 | El dueño del negocio no sabe cómo configurar Hermes ni apuntarlo al MCP server | Alta | Alto | **Mitigación entregada (2026-09-24, ADR-0017)**: la TUI `admin tui` trae la opción 7 "Configurar Hermes" que bootstrap-ea `~/.hermes/config.yaml` automáticamente (merge + snippet fallback + validación de bind). Documentación paso a paso y setup remoto por SSH quedan como respaldo. |
| R6 | La base de datos SQLite crece sin control con el historial de reservas | Baja | Medio | Política de archivado anual: mover reservas > 2 años a tabla `bookings_archive`. Evaluar en Fase 3. |
| R7 | Cambios en la API o pricing de OpenAI/Anthropic dejan a Hermes sin LLM funcional | Media | Alto | El sistema MCP es agnóstico del LLM; el cliente puede cambiar de proveedor. Documentar alternativas (modelos locales, otros SaaS) en `docs/`. |

### 8.2 Dependencias

| # | Dependencia | Tipo | Estado | Owner |
|---|-------------|------|--------|-------|
| D1 | Hermes agent con soporte MCP sobre Streamable HTTP | Bloqueante | Externa, se asume disponible | Cliente |
| D2 | VPS o PC del cliente con SO soportado — **assets publicados para Linux x86_64/arm64 y macOS 13+ amd64/arm64** (el zip de Windows existió hasta v0.10.0; hoy Windows corre vía WSL2 con el asset Linux, covenant 2026-11-01) | Bloqueante | Aprovisionar por el cliente | Cliente |
| D3 | Suscripción a un LLM (OpenAI, Anthropic, etc.) | Bloqueante | Aprovisionar por el cliente | Cliente |
| D4 | Cuenta de WhatsApp Business / Telegram Bot | Paralela | Configurar por el cliente vía Hermes | Cliente |
| D5 | Librería MCP para Go (oficial o comunitaria) | Bloqueante para Fase 2 | A evaluar al inicio de Fase 2 | Kike |

---

## 9. Glosario y Referencias

### 9.1 Glosario

- **MCP (Model Context Protocol)**: protocolo abierto que permite a un agente de IA invocar herramientas (tools) de un servidor externo de forma estandarizada. Spec: <https://modelcontextprotocol.io>.
- **Streamable HTTP**: variante de transporte de MCP (spec 2025-11-25) sobre HTTP/JSON-RPC en una sola conexión, sin Server-Sent Events. Usado en este proyecto para que Hermes consuma los tools MCP.
- **Hermes**: agente de IA conversacional open source que actúa como interfaz de usuario natural para el cliente final. No es parte de este proyecto; el cliente lo instala por separado.
- **Loopback / `127.0.0.1`**: dirección IP que apunta a la propia máquina. El puerto 3001 está expuesto solo en loopback para que solo procesos locales (como Hermes en la misma VPS) puedan acceder.
- **WAL (Write-Ahead Logging)**: modo de SQLite donde las escrituras se appendean a un log antes de aplicarse al archivo principal. Mejora la concurrencia entre readers y writers.
- **`busy_timeout`**: cantidad de milisegundos que SQLite espera a que se libere un lock antes de retornar `SQLITE_BUSY`. Configurado en 5000 ms.
- **FTS5**: extensión de SQLite para búsquedas de texto completo con ranking por relevancia. Tablas virtuales que se sincronizan con triggers.
- **Prompt interactivo**: pregunta que el script `install.sh` hace al usuario vía `read -p` (bash). Se valida con regex antes de avanzar; el valor se persiste en `setup.json.tmp` (checkpoint) tras cada respuesta válida. Equivale funcionalmente a un campo de formulario en una TUI pero sin la complejidad de un framework.
- **Checkpoint de setup**: archivo `~/.config/mcp-appointments-crm/setup.json.tmp` que el `install.sh` escribe tras cada prompt válido. Si el usuario cancela, el checkpoint queda con los datos ingresados hasta el momento; re-ejecutar `install.sh` ofrece [R]esumir / [S]tart over / [Q]uit.
- **Self-hosted / Self-Hosted**: modelo de despliegue donde el software corre en infraestructura del cliente, no en la nube del proveedor.
- **Single-tenant**: una instalación del sistema sirve a un único negocio. La base de datos es privada de ese negocio.
- **Multi-staff**: dentro de un mismo negocio (single-tenant), el sistema soporta varios profesionales con agendas independientes.
- **Pull-based alerts**: arquitectura donde el sistema genera alertas persistidas y el agente las consume cuando está listo, en lugar de hacer push proactivo.

### 9.2 Referencias

- `docs/SDD.md` — documento original con la idea del proyecto, análisis previos y la especificación técnica de base que dio origen a este PRD.
- `docs/common/prd-template.md` — template usado para estructurar este PRD.
- `openspec/config.yaml` — configuración del SDD workflow (reglas por fase, comandos, TDD).
- `AGENTS.md` — convenciones del proyecto para los agentes AI, coding standards, pre-commit checklist.
- `internal/db/database.go` — implementación actual del schema SQLite (Fase 0 previa al PRD).
- Spec del protocolo MCP: <https://modelcontextprotocol.io>.
- `modernc.org/sqlite`: <https://pkg.go.dev/modernc.org/sqlite>.

---

## 10. Historial de Cambios

| Fecha | Versión | Autor | Cambios |
|-------|---------|-------|---------|
| 2026-11-27 | 1.50 | Kike + Gentleman | **Release v0.15.0 (minor) — el asset de release shippea el uninstaller y el install desde release deja de asumir un clone del repo** — 4 commits desde v0.14.0 al momento del tag. **(1) Packaging + installer (issue #292, PR #293)**: `archives.files` de GoReleaser incluye `scripts/uninstall.sh` junto a `backup.sh`; `install.sh` lo siembra en `$DATA_DIR/scripts/` **best-effort** (un asset viejo pineado advierte y nunca aborta el install), molde de `install_backup_script`; docs con los tres caminos al uninstaller (repo clone / copia sembrada / fallback curl-desde-tag). **(2) Hardening de la deuda del review (issue #294, PR #295)**: `chmod 0700` solo cuando `$DATA_DIR/scripts` se crea, en **ambos** seeders (un reinstall nunca impone cambio de permisos sobre estado existente válido); cobertura de las branches cp-fail/mv-fail (warn + return 0 + cero temporales, shims de PATH) y re-seed idempotente; el fallback documentado pasa a **verificado** (asset + `checksums.txt` + extract) para tags que shippean el uninstaller, con caveat explícito para tags legacy; nota `+x` alineada con el `chmod 0755` del installer. **Verificación**: RED→GREEN en ambos ciclos (59→65 tests en `install_deploy_test.sh`, los 59 preexistentes sin cambios = diferencial del molde compartido), suite shell 9/9, pipeline completo (fmt/vet/lint/build/test -race), review nativo APPROVED con autoridad quemada en ambos candidatos (`review-80ed21f438861cd4`, `review-a0afd3d85d44153a`, lentes risk+reliability), CI verde en los merges de `main` y `goreleaser check` validando el contract del asset. |
| 2026-11-23 | 1.49 | Kike + Gentleman | **Release v0.14.0 (minor) — la superficie MCP pasa de 25 a 27 tools y `tools/list` deja de ser role-independiente** — 25 commits desde v0.13.0, de los cuales 12 son de ciclos previos que nunca vieron un release. **(1) Agent surface (T1, issues #265/#267)**: `tools/list` devuelve solo las tools que el caller resuelto puede invocar — owner 27, admin 16, staff 13, client 11 — con un predicado único, `auth.CanInvoke`, que es literalmente el mismo que autoriza `tools/call`; el middleware se registra solo si hay política y avisa en construcción si no la hay, y el fail-open sin caller quedó declarado como requisito en `REQ-MT-005` con un test que lo pinea. **(2) Self-read (feat-staff-self-read, #276)**: tool nueva `get_professional` (`{professional_id?}`, ausente = propio) con filas `{owner, admin, staff}`, y `get_professional_schedules` pasa de owner-only a `{owner, admin, staff}` en sus **tres** capas (fila RBAC, `RequireRole` del use case y el guard de `SchedulesRepo`) — el staff lee su registro y su agenda, un id ajeno es `FORBIDDEN`. **PII a nivel de campo**: `email`/`phone` cruzan solo para el owner y para el propio profesional; el admin ve el registro sin datos de contacto, y la rama "self" exige rol `staff` porque el `CHECK` de `accounts` permite un `professional_id` en filas admin. **(3) Correcciones de autorización** (#278/#279/#284/#285/#286): el rechazo de alcance dejó de disfrazarse de `UNAUTHENTICATED` en el repositorio de profesionales y en `SchedulesRepo` (un caller autenticado con el recurso fuera de alcance recibe `FORBIDDEN`), `FindActive` **dejó de ser fail-open** (un staff sin vínculo recibía el plantel completo; el estado lo prohíbe el schema pero un `Caller` en memoria puede cargarlo), y la normalización del vínculo profesional quedó en **una sola** función (`auth.CallerProfessionalID`) consumida por los dos predicados de lectura, las tres puertas del borde de reservas y los cinco adapters de repositorio — convergerla cerró además un `"" == ""` que admitía en el alcance de reservas. **(4) Features ya mergeadas y nunca releaseadas**: `find_available_slots` (#242, la tool 26), el rol `client` operando sus propias reservas y cancelaciones (#252) y su lectura del perfil y del catálogo activo (#256). **(5) Deuda saldada**: mapa `ToolRBAC` de fuente única con prueba del wiring embarcado (#250), literal de rechazo único en 16 sitios + `auth.MsgAuthRequired` (#273), disponibilidad sin el lector caller-scoped (#246), especialidades que ya no filtran disponibilidad (#262), rechazo de un `find_available_slots` de staff sin `professional_id` (#260) y barridos de advisories (#258, #275). **Verificación**: pipeline completo (fmt/vet/lint/build/test -race) en cada PR, review nativo APPROVED con autoridad quemada en cada candidato, CI del merge commit verificado en los 13 merges de hoy, y **smoke contra el binario real** (HTTP + SQLite reales, base temporal): `tools/list` 27/16/13/11 por rol, `get_professional` propio con PII para el staff, sin PII para el admin, `-32001` para el client, y `-32002` para un id ajeno en ambas lecturas. La fila 1.48 documentaba v0.13.0 mientras este header seguía diciendo v0.12.2: esta fila lo corrige. |
| 2026-11-13 | 1.48 | Kike + Gentleman | **Release v0.13.0 (minor) — el puerto default pasa a `3001` y el instalador endurece su pre-flight** — tres cambios de comportamiento desde v0.12.2. **(1) Puerto default (PR #226, docs #228/#230)**: el default del MCP es `3001` en los tres lados — constante del binario, fallback del instalador y el archivo de entorno que se escribe en el primer install. El motivo es estructural, no estético: el puente WhatsApp de Hermes ya ocupa `3000` por default y su resolver nunca asigna otro, así que con el orden de instalación documentado (Hermes primero) el puerto estaba tomado por un prerequisito antes de arrancar. **Las instalaciones existentes NO se mueven**: el instalador nunca reescribe un archivo de entorno existente, así que cada host queda fijado por el suyo y el upgrade es silencioso; la precedencia tampoco cambia (entorno del proceso > archivo > default). Es **minor y no patch** porque cambia una conducta observable de la instalación nueva. **(2) Instalador (PR #232, docs #234)**: `mcp_effective_port` ahora parsea el puerto igual que el binario (`LoadDotEnv`: recorta y quita un par de comillas) — antes, un valor escrito entre comillas hacía que el pre-flight sondease un puerto que ningún listener podía matchear y reportase **libre un puerto ocupado**, camino directo al crash-loop que ese chequeo existe para evitar; además valida el puerto resuelto y **falla cerrado** (el archivo que el upgrade deja intacto no se validaba en ningún lado), y el resumen post-install reporta el puerto **efectivo** en vez de un literal (con un puerto personalizado imprimía otro). **(3) TUI (PR #220)**: el advisory del allowlist dejó de poder pintar una auditoría vieja como si fuera la actual — sello monotónico más slot armado reemplazan un `bool` sin correlación — y el reporte del runtime quedó acotado en cantidad y ancho de líneas. **Verificación**: pipeline completo (fmt/vet/lint/build/test -race) más suite shell del instalador en 56 tests, los cuatro PRs con review nativo APPROVED y receipt quemado (`review-5c8578023bfdfd87`, `review-70350b21d34b1aa4`, `review-8f254125b8105326`, `review-7ce3a98987431d4f`), y smoke de instalación nativo en macOS en verde. **La VM sigue en v0.12.2 con su puerto fijado en 3000**: moverla a 3001 es una decisión aparte (editar el archivo de entorno y reconfigurar Hermes), no la toma el release. |
| 2026-11-13 | 1.47 | Kike + Gentleman | **Puerto default del producto: `3001` (issue #229)** — el default del MCP pasa de `3000` a `3001` en los tres lados, ya alineados: constante del binario (`defaultPort` en `internal/mcp/config.go`), fallback del instalador y el `.env` que se escribe en el primer install. **Motivo**: el puente WhatsApp del runtime Hermes ya default a `127.0.0.1:3000` y su resolver nunca asigna otro (`standalone_bridge_port` es literal "never allocates"), de modo que con el orden de instalación documentado (Hermes primero, este server después) el puerto estaba tomado por un prerequisito antes de que arrancáramos. **Las instalaciones desplegadas no se mueven**: `ensure_env_file` nunca reescribe un `.env` existente (REQ-INS-007), así que cada una queda fijada por su propio archivo dotenv; la precedencia tampoco cambia — entorno del proceso > archivo `.env` > default (las filas 1.30 y 1.34 conservan su redacción invertida como historia: esta fila corrige el registro). **Recomendación retirada**: el consejo obsoleto *"si corrés WhatsApp poné `MCP_PORT=3001`"* sale de `README.md`, `docs/installation.md`, `docs/maintenance.md` y `docs/deployment.md`, porque el default ya resuelve la colisión solo. **Contrato**: el párrafo normativo **Port hygiene (same-host install)** de `gateway-contract.md` §6.1 se reescribe entero — declara que los dos defaults ya no colisionan (MCP `3001`, bridge `3000`) sin afirmar que el bridge se haya movido, y conserva las dos palancas recíprocas (`MCP_PORT` de este lado, `platforms.whatsapp.extra.bridge_port` del otro) para el operador que mueva cualquiera de los dos. **Registros y specs**: ADR-0007 (registro canónico del default: default `3001`, precedencia y "sin fallback automático" intactos, alternativas rechazadas coherentes) más los ADRs que lo citan (0001, 0008, 0012, 0014, 0017, 0018, 0019), las specs vivas (`mcp-transport`, `install-service` REQ-INS-007 y su escenario de primer install, `setup-seeder`), `openspec/config.yaml` y el cuerpo de este PRD (endpoint, RNF, roadmap y glosario). `docs/SDD.md` y `openspec/changes/archive/**` quedan congelados. **Entrega**: PRs #226 (código + instalador + tests), #228 (docs de operación) y #230 (registros, contrato y specs; cierra la issue #229) — **release pendiente**, decisión aparte del owner: esta fila no declara tag. |
| 2026-11-12 | 1.46 | Kike + Gentleman | **Release v0.12.2 (patch): el detector de allowlist dejaba de gritar en falso** — v0.12.1 ya mostraba el advisory en la TUI, pero en el VM reportó el bloque completo de remediación para **dos canales que estaban exactamente en el mínimo** (`✓ skills, todo, memory, clarify` + `mcp-appointments all tools enabled`). Causa: `enabledChannelToolsets` separaba los nombres habilitados por el **punto medio** que usan los *fixtures* de este paquete, mientras el runtime imprime `<nombre>  <emoji> <descripción>` por línea — cada «nombre» parseado arrastraba su descripción, nunca coincidía con el conjunto mínimo y `channelAllowlistIsMinimal` respondía **«no puedo confirmar» en toda instalación sana**. Un detector que siempre alarma es peor que ninguno: entrena al operador a ignorar la única señal que debía importar. Fix (PR #214): se toma el **primer campo** de cada entrada como nombre del toolset, conservando el punto medio como separador sólo-de-fixtures; la política conservadora no se toca (sigue diciendo «no es mínima» cuando de verdad no puede probarlo). El test nuevo usa **la salida real capturada del VM** (RED: `enabled[0] = "skills  📚 Skills", want "skills"`). Review nativa APPROVED + burned (`review-ba1b363f93bae343`, risk+reliability, **sin advisories**). Lección: los fixtures codificaban el formato que *suponíamos*; todos los tests pasaban y producción fallaba — mismo patrón que el defecto de la TUI del patch anterior. |
| 2026-11-12 | 1.45 | Kike + Gentleman | **Release v0.12.1 (patch): el advisory de allowlist se ve en la TUI** — v0.12.0 lo publicó cableado **sólo en el flujo de consola**: `mcp-server admin tui`, que es la interfaz principal, tiene su **propia** pantalla de éxito y quedaba muda (defecto detectado por el owner al correr la opción 7 en el VM minutos después del upgrade; el review nativo no lo vio porque el cambio era correcto en el único path que tocaba). Fix (PR #208): el probe corre como **`tea.Cmd`** — nunca inline en `Update`, hace shell-out de hasta 5 s — y aterriza como `allowlistMsg` que re-renderiza la misma pantalla sumando el aviso y preservando su severidad; guard **`allowlistPending`** (limpiado en `withScreen`) descarta respuestas tardías para que un probe lento no pinte sobre otra pantalla; un probe fallido degrada al aviso genérico sin perder el éxito; sigue read-only. Los canales salen de **una fuente única** (`tui.DefaultAllowlistPlatforms()`), compartida por consola y TUI, para que las dos presentaciones no puedan divergir. Tests por mensaje (5): mínima ✓, tools peligrosas con el comando exacto, fallo → genérico sin texto crudo, cascada fallida conserva `infoError` y recibe el aviso, y guard de llegada tardía. Review nativa APPROVED + burned (`review-620516a374297bfb`); sus 3 advisories informativos quedan parkeados junto a los 4 previos (issue #209). |
| 2026-11-12 | 1.44 | Kike + Gentleman | **Release v0.12.0 (minor) — la opción 7 audita la allowlist de tools del canal: el default abierto deja de ser silencioso ([#195](https://github.com/egkike/mcp-appointments-crm/issues/195) + PR #196)** — el headline del ciclo: después del write del server entry y del cascade de skills de ADR-0020, "Configurar Hermes" lee el reporte del propio runtime (`hermes tools list --platform <canal>`, `exec.CommandContext`, argv fijo, sin shell) y imprime un advisory **read-only** en tres estados — (1) canal ya en la allowlist mínima → **una línea** con la allowlist efectiva; (2) toolsets/plugins peligrosos → el **reporte verbatim** del runtime más el comando exacto `hermes tools disable --platform <canal> …` y el puntero `docs/installation.md`; (3) `hermes` ausente, comando fallido o cualquier otro agente → **aviso genérico** (el riesgo no es específico de Hermes). **Nunca escribe `config.yaml`** (es propiedad del runtime) y su fallo jamás rompe un write ya exitoso. Cuatro rondas informativas de review cerraron la superficie en el mismo ciclo, resumidas como una sola cláusula de hardening: los nombres derivados del reporte se filtran contra `^[a-z0-9][a-z0-9_-]*$` antes de entrar al comando que el operador copia en un shell (**cierre de la clase shell-injection**, #198 → #200), el recorte UTF-8 del reporte pasa de **O(n²) a coste lineal** (medición del propio ciclo: un reporte de 2 MiB tardaba **25.8 s** antes del fix, #200, refinado a "prefijo válido más largo" en #202), el sondeo corre con presupuesto propio (5 s, sin heredar la cancelación del llamador) y sólo honra el deadline del llamador mientras sea usable —mínimo 250 ms, con caída al presupuesto normal (#198, #202, #204)—, un write de consola fallido **reintenta en stderr** en vez de desaparecer (#200), y el reporte se renderiza acotado (corte de 8192 bytes, marcador que nombra los bytes realmente mostrados) y sanitizado en **ambos** caminos, corto y acotado (#198, #200, #202, #204). Los PRs de review son #198 (6 hallazgos), #200 (7), #202 (2) y #204 (2). **Correcciones de disclosure de seguridad** (#188, #190, #194): `gateway-contract.md` §8 e `installation.md` corrigen la afirmación de que el boundary por plataforma viene activo —existe (`platform_toolsets`) pero está **APAGADO** por default, y los bundles de canal son **full-access** (`_HERMES_CORE_TOOLS`: `terminal`, `write_file`, `patch`, `execute_code`, `browser_exec`, `computer_use`, `delegate_task`)— y agregan el procedimiento verificado de allowlist mínima con los pasos exactos del CLI (`tools list` → `tools disable` → `tools list`), incluido que quitar sólo `code_execution` no alcanza y que no hay un-disable por bundle. **Fix de CI** (#192): `pr-gate.yml` fija `cancel-in-progress: false` — GitHub cuenta un required check **cancelado** como failure y bloqueó PRs válidos (#188 y #190, ambos el 2026-11-12, con contenido entero verde). Base del release: **Go 1.27.4** (#185, release de seguridad: `net/http`, cgo, toolchain, `crypto/{tls,rsa,hkdf,fips140}`; `net/http` es el transporte SSE loopback de este server). **Deuda documentada (decisión del owner 2026-11-12)**: quedan **cuatro advisories informativos** —`R3-1` y `R3-2` (reliability, SUGGESTION), `R4-001` y `R4-002` (resilience, WARNING), lineage `review-43a2d36e3f0cfce1` sobre el código de `73337e1`— sin más rondas de fix: cada fix-set genera advisories nuevos sobre el código que introduce (curva observada 6 → 7 → 2 → 2 → 4) y el valor restante es de precisión sobre caminos degradados, no de comportamiento normal. Cero cambios de contrato MCP: 25 tools y RBAC intactos. |
| 2026-11-12 | 1.43 | Kike + Gentleman | **La opción 7 deja de ser muda ante el default abierto del canal: la allowlist mínima se audita y se imprime ([#195](https://github.com/egkike/mcp-appointments-crm/issues/195))** — después de escribir el server entry y de completar el cascade de skills de ADR-0020, "Configurar Hermes" corre `hermes tools list --platform <canal>` (sólo lectura, `exec.CommandContext` con timeout de 5 s, sin shell ni interpolación de input) sobre los dos canales que este producto documenta (`whatsapp` y `telegram`), e imprime tres estados: (1) canal ya en la allowlist mínima → **una línea** por canal (`Allowlist del canal whatsapp: mínima ✓ (skills, todo, memory, clarify + mcp-appointments)`); (2) no se puede confirmar → **bloque con la salida literal** del runtime (impresa tal cual, nunca parseada ni resumida), la lista recomendada `mcp-appointments, skills, clarify, memory, todo`, el comando exacto `hermes tools disable --platform <canal> code_execution terminal file browser web computer_use delegation cronjob image_gen tts vision session_search connections homeassistant` y el puntero `docs/installation.md` → "Allowlist mínima recomendada"; (3) `hermes` ausente, comando fallido o cualquier otro agente en juego → **aviso genérico** que nombra el riesgo real: no es específico de Hermes, cualquier agente con canal trae sus propias tools y este aviso es la única señal que ese operador recibe. Detección **conservadora**: sólo se afirma "mínima" cuando la línea `✓ enabled` lista **exactamente** los cuatro toolsets mínimos (sin extras ni nombres desconocidos) y el MCP `mcp-appointments` sigue en `all tools enabled`; cualquier otra forma de salida cae al bloque con comandos, porque el error caro es decirle "estás seguro" a un canal abierto. **Nunca escribe la config** (`config.yaml` es propiedad del runtime) y su fallo jamás rompe el flujo: el write ya sucedió. Seam inyectable `ToolsListRunner` (default `tui.RunHermesToolsList`, fakes en los tests — ningún test ejecuta un binario real): copy y composición en `internal/tui/allowlist.go`, wiring de consola en `cmd/mcp-server/admin_tui_allowlist.go`. Cero cambios de contrato MCP: 25 tools y RBAC intactos. Revisión nativa `review-31f0cd0ec05ba47e` (PR #196): se corrigen sus seis avisos informativos — el comando derivado del reporte y no de una lista fija, el canal no auditable se nombra en vez de desaparecer, el sondeo usa su propio timeout sin heredar la cancelación del llamador, el aviso genérico dice la categoría del fallo (binario ausente / comando fallido / reporte vacío), el reporte literal se acota a 8192 bytes con marcador de truncado, y un fallo de consola en el aviso ya no rompe un write exitoso. Segunda ronda informativa `review-3d5cd6b6401b0104` (mismo PR): los nombres derivados del reporte se validan contra `^[a-z0-9][a-z0-9_-]*$` antes de entrar al comando que el operador copia en un shell, el aviso se reintenta en stderr si stdout falla, el recorte UTF-8 pasa de O(n²) a coste acotado, el sondeo respeta además el deadline del llamador (sólo su cancelación queda desacoplada), el marcador de truncado dice los bytes realmente mostrados y un reporte no imprimible se explica en una línea fija. Última ronda informativa `review-a6bc9ad3018847c5` (PR #202): un byte inválido en el medio del reporte ya no descarta el reporte completo — se imprime el prefijo válido más largo y sólo se pierde la cola corrupta —, y un deadline del llamador ya vencido deja de entregarle al sondeo un contexto muerto al nacer, que reportaba "el comando falló" señalando un comando que estaba bien: ahora cae al presupuesto propio de 5 s y el operador conserva la evidencia de la auditoría. |
| 2026-06-24 | 1.0 | Kike | Creación inicial del PRD a partir de `docs/SDD.md` y `docs/common/prd-template.md`. Incluye 9 RF (Must + Should), 11 RNF, 5 fases de roadmap y 7 riesgos identificados. |
| 2026-06-26 | 1.1 | Kike | ADR-0008: reemplazo de `config-wizard` TUI (Bubble Tea) por prompts interactivos en `install.sh` con checkpoint. RF1 reformulado, Fase 4 simplificada (M→S), eliminadas referencias a TUI/MVU/Bubble Tea del alcance y glosario. |
| 2026-06-29 | 1.2 | Kike | ADR-0009: nuevo modelo de autorización. Nueva §3.8 "Modelo de Autorización" + nota en §3.7.12 clarificando que `business_profile.messenger_id` es el bot del negocio (no el admin). Tabla `accounts` como whitelist para admin/staff; clients identificados por su presencia en `clients`. Header `X-Caller-Id` inyectado por el cliente MCP (no por el LLM). 3 capas de enforcement: middleware coarse-grained + repos medium-grained + SQL fine-grained con `WHERE professional_id/client_id`. Defensa contra LLM comprometido (no puede falsificar el caller). Implementación ordenada como change SDD `feat-authorization` antes de PR 3 de `feat-db-layer`. |
| 2026-06-29 | 1.3 | Kike | ADR-0009: refinamiento operacional del modelo de auth. Nuevo rol `owner` (con permisos de `admin` + capacidad exclusiva de crear/eliminar otros admins); single-owner invariant enforced a nivel DB via trigger SQLite + repo check. Soft delete via `Deactivate(ctx, id)` reemplaza hard delete (preserva historia). Audit log MUST via `*slog.Logger` estructurado en `Create`/`Deactivate`/`Update` (operaciones críticas). Nueva §3.8.8 "TUI menú operacional" — sub-comando `mcp-appointments-crm admin tui` (Fase 2+, otro proceso, no invocable por el LLM; defense-in-depth). Seed del owner movido a TUI menú (Fase 2). `install.sh` ya no crea la fila del owner; el operador la crea vía `mcp-appointments-crm admin tui` en la primera configuración. Fase 2 ampliada para incluir el TUI menú. |
| 2026-06-29 | 1.4 | Kike | ADR-0011: owner/admin/staff que también son clientes del negocio (mismo phone, doble rol). El `CallerResolver` ejecuta 2 queries cuando la cuenta existe en `accounts` (popular el `ClientID` desde `clients`). Permite que el dueño se corte el pelo en su propia peluquería sin fricción. Defense-in-depth intacta: el `Role` del `Caller` (no el `ClientID`) determina los permisos. Setup vía TUI menú "Add Yourself as Client" (Fase 2+). Nueva subsección en §3.8.8 documenta el caso. |
| 2026-06-29 | 1.5 | Kike | ADR-0012: segundo canal de comunicación — el Chat nativo de Hermes (local CLI/IDE), además del bot de WhatsApp/Telegram. El TUI menú guarda el `X-Caller-Id` del owner en `~/.config/mcp-appointments-crm/caller-id` durante el seed (Fase 2). El Chat es sub-comando del binario (`mcp-appointments-crm hermes chat`), corre en la VPS, se conecta al MCP server en loopback. Override con `MCP_CALLER_ID` env var (debug, multi-user). Defense-in-depth: admin del OS (SSH) sigue siendo el gatekeeper; el LLM no puede falsificar el caller_id. Nueva subsección §3.8.9 documenta el caso. |
| 2026-07-16 | 1.6 | Kike | PR 3a de `feat-db-layer` mergeado en main (commit `1fc3eb1`, PR #9): 5 repos nuevos con `auth.Caller` integration (`Professionals`, `Schedules`, `PendingAlerts`, `Bookings` + `datetime` helpers + `auth_helpers`). `BookingsRepo.RescheduleBooking` ahora usa el mismo atomic `UPDATE ... WHERE NOT EXISTS` que `CreateBooking`, con disambiguation post-UPDATE (overlap vs cancelación concurrente vs borrado concurrente, vía re-query de `status`). `GetBooking`/`CancelBooking`/`RescheduleBooking` usan dynamic WHERE auth (cross-tenant y not-found colapsan a `ErrNotFound` — no existence oracle). §3.8.4: ejemplo de código actualizado de `ListBookings` (no implementado) a `GetBooking` (implementado, con switch por role y filtro WHERE). §3.8.7: orden de implementación documenta que `feat-authorization` + `feat-db-layer` PR 1+2+3a están mergeados, falta PR 3b para cerrar Fase 1. §3.7.13: nuevo "Paso 4b" documenta el atomic guard + disambiguation de `reschedule_booking`. §7: status de Fase 1 actualizado (3 de 3 PRs mergeados, falta `CheckAvailability` para cerrar la fase). **Deuda de auth pendiente**: los 3 repos de PR 2 (`services`, `clients`, `business_hours_exception`) aún no tienen `auth.Caller` wiring; un change de follow-up `feat-repository-auth-integration` está planeado antes de Fase 2. |
| 2026-08-09 | 1.7 | Kike | Fase 1b (clean-architecture-refactor) archivada (commit `988baeb`): `internal/model/` eliminado, capas `internal/domain/` y `internal/application/` en producción, ADR-0013 registra la arquitectura. Fase 1 cerrada (CheckAvailability implementado como use case). Deuda de auth reducida: `services.go` con `auth.Caller` wiring; `clients.go` y `business_hours_exception.go` pendientes (`feat-repository-auth-integration`). Decisión de transporte MCP (2026-08-09): Streamable HTTP via go-sdk v1.2.0 (Plan A), JSON-RPC manual como Plan B — change `feat-mcp-transport` planeado en openspec. |
| 2026-08-20 | 1.8 | Kike | **Fase 2 (mcp-server-core) CERRADA** — `feat-mcp-transport` ejecutado y archivado (PRs #46/#47, `openspec/changes/archive/2026-08-19-feat-mcp-transport/`): transporte Streamable HTTP con go-sdk, 6 tools MCP (`check_availability`, `create_booking`, `get_booking`, `cancel_booking`, `reschedule_booking`, `get_business_profile`), auth middleware integrada (X-Caller-Id + RBAC + `caller_role` en logs), DI con 6 use cases en `main.go`. Verify final 24/24 REQ, 34/34 escenarios, 276 tests, cobertura 89.7%. Follow-ups S-1..S-4 cerrados (PR #48, 2026-08-20): 403 con rol real, `Flush` y `ResolveSlotContext` al 100% de cobertura. §3.5: `internal/mcp/` marcado implementado. §3.8.7: estado actualizado (handlers MCP ✅, TUI ⏳, deuda de auth `clients.go`/`business_hours_exception.go` verificada pendiente). §5.1: estados de RF2/RF6. §7: Fase 2 cerrada, pendientes (TUI admin, service templates, docs Hermes, `update_business_profile`); siguiente Fase 3. |
| 2026-08-23 | 1.9 | Kike | **Deuda auth CERRADA + Go 1.26.7** — `feat-repository-auth-integration` mergeado (PR #50, `5aca28d`, 7 REQ, 22 escenarios, JD 2/2 PASS): `clients.go` (8 métodos) y `business_hours_exception.go` (4 métodos) cableados con `auth.Caller` (helper `AND id = ?`, `RequireRole`/`RequireCaller`, fix `GetOrCreate` phone==caller.ID, FTS operator hardening). `go.mod` bumpeado 1.26.6→1.26.7 (PR #49, `4e059ca`). PRD §3.8.7-6 y §7 actualizados: Fase 3 desbloqueada, sin prerequisitos pendientes. |
| 2026-09-02 | 1.10 | Kike | Fase 3 mcp-server-advanced cerrada (PRs #51-#54, 11 tools, 16/16, verify 1/1 43/43, archive 2026-09-02) |
| 2026-09-04 | 1.11 | Kike | **Fase 4 (install.sh prompts) CERRADA** — PRs #55/#57/#58 (12 REQ, 41 escenarios, 36 tests), receipts RDD quemados, archive `openspec/changes/archive/2026-09-04-feat-install-prompts/`. RF1 y DoD Fase 4 marcados completos; siguiente Fase 5. |
| 2026-09-06 | 1.12 | Kike | **Fase 5 (install-and-service) CERRADA** — PRs #62/#66/#67/#68 (29 REQs, 5 specs nuevas, receipts RDD quemados incl. 2 correcciones acotadas), archive `openspec/changes/archive/2026-09-06-feat-install-and-service/`. DoD Fase 5 marcado completo (código+tests; VM real y matriz macOS quedan post-merge); siguiente Fase N. |
    | 2026-09-11 | 1.13 | Kike + Gentleman | **Setup import CERRADO (issue #71)** — `feat-setup-import` en 3 PRs chained (#72 loader 1033 LOC, #73 seeder 736 LOC, #74 wiring 11 LOC; sin exception): `internal/config` loader + seeder transaccional + hook en `cmd/mcp-server/main.go`; verify 12/12 REQ 29/29 escenarios, receipts RDD quemados, GGA passed, CI verde. Specs canónicos `setup-loader`/`setup-seeder` nuevos + `business-profile` enmendado; archive `openspec/changes/archive/2026-09-11-feat-setup-import/`. RF1 suma criterio de siembra en primer arranque; backlog Fase N actualizado (quedan TUI+owner seed y GoReleaser). |
| 2026-09-13 | 1.14 | Kike + Gentleman | **Veracidad de distribución (Windows + release real)** — auditoría del release publicado reveló que v0.3.0 trae **un solo binario** (`mcp-appointments-crm_Linux_x86_64.tar.gz` + `checksums.txt`), y que los paths Windows documentados (`scripts/install.ps1`, `mcp-server --register-service`, template Task Scheduler) nunca se implementaron: la automatización de Windows fue non-goal declarado de Fase 5 (`openspec/changes/archive/2026-09-06-feat-install-and-service/`, REQ-SU-004). §3.5: matriz cross-compile con columna "Publicado hoy" y nombres canónicos de archive GoReleaser (antes `mcp-server-linux-amd64`, inexistente); lista de templates sin el XML Windows que no existe; nota de layout Windows como diseñado-no-implementado. §5.1: DoD de Fase 5 separa target de publicado — Linux x86_64 verificado, macOS/Windows marcados pendientes. §6: D2 acota "SO soportado" a Linux x86_64 hoy. §7: nuevo item de backlog "Instalación y soporte Windows" + item GoReleaser precisado con el estado real de distribución. ADR-0014 Decision 3 y `docs/deployment.md` marcados como target no implementado. |
| 2026-09-17 | 1.15 | Kike + Gentleman | **Tools Hermes de mantenimiento de datos operativos ENTREGADOS (Fase N, [ADR-0015](../architecture/0015-hermes-operational-maintenance.md))** — 8 tools MCP owner-only (`update_business_profile`, `create_service`, `update_service`, `delete_service`, `create_professional`, `update_professional`, `upsert_schedule`, `delete_schedule`): la superficie MCP pasa de 11 a 19 tools. Hermes ya puede modificar perfil, servicios, profesionales y horarios/agendas post-install, y `update_business_profile` deja de faltar (RF2 completo). RBAC owner-only en el MVP; admin parcial diferido. §5.1: Estado de RF2 actualizado. §7: backlog Fase N — item de mantenimiento y gap de edición post-install marcados resueltos. `README.md`, `docs/installation.md` y `docs/demo-plan.md` alineados (19 tools). |
| 2026-09-18 | 1.15a | Kike + Gentleman | **GoReleaser + releases por CI ENTREGADO (Fase N)** — `.goreleaser.yaml` + `.github/workflows/release.yml`: cada tag `vX.Y.Z` publica los 5 archives + `checksums.txt` (v0.4.0 primera, v0.5.0 el 2026-09-22). Registro del bot WhatsApp per-sender como item de Fase N (§7, commit e57cbf6). |
| 2026-09-23 | 1.15b | Kike + Gentleman | **Micro-debt agregado ENTREGADO** (PR #96, issue #95): validación estricta de day keys/HH:MM con mensajes pluralizados, fix de slots que cruzan medianoche, hardening FK 1811, telemetría derivada del wiring, cobertura de integración. |
| 2026-09-24 | 1.16 | Kike + Gentleman | **TUI Configurar Hermes ENTREGADA (Fase N, [ADR-0017](../architecture/0017-hermes-config-tui.md))** — opción 7 de la TUI (Bubble Tea + consola): bootstrap de `~/.hermes/config.yaml` sin YAML manual (merge preservando claves ajenas, `X-Caller-Id: "<teléfono>"` quoted, endpoint desde `MCP_BIND`/`MCP_PORT` con validación de bind, snippet fallback); dependencia `gopkg.in/yaml.v3`. Además PR #100: higiene de follow-ups (bootstrap lazy, plumbing del signal context, handler cacheado) y desviación documentada del round-trip. Release v0.6.0 (6 assets). §3.8.8, §4 R5/D2, §7 y matriz de distribución actualizados. |
| 2026-09-24 | 1.17 | Kike + Gentleman | **Higiene completa — cero deuda de hallazgos** — PR #102: disposition de los 8 hallazgos informativos del gate de hermes-config-tui/hygiene (cadena Hermes única `ApplyHermesConfig`, shape único `tui.HermesConfig`, resolver con retry en fallo, `HermesDocument` pointer-receiver, clasificador loopback compartido `internal/loopback.Classify`, handler `/mcp` construido una vez, test de propagación del signal context, `writeConsole` sin `any`); PR #104: disposition de los 5 advisory SUGGESTION del propio gate (home decision documentada, fallthrough legible, `Classify` sin `net.IP` muerto, anclas honestas en 2 tests). Gate nativo APPROVED primera pasada (`review-7b524be75481095e`, receipt quemado) + readback estructural PASS. Release v0.6.1 (6 assets). |
| 2026-09-26 | 1.18 | Kike + Gentleman | **Smoke from-zero v0.6.1 ENTREGADO** en VM tras limpieza manual (bitácora demo-plan, F-1/F-2/F-3) y **refinamiento del backlog WhatsApp per-sender** (§7): sesión SIEMPRE con el número del negocio (`messenger_id`); escenarios A (owner ≠ negocio, resolución simétrica por JID) y B (owner = negocio, **self-chat soportado por decisión de producto** como canal owner); cadena de resolución por emisor accounts → `clients.phone` → desconocido común a ambos. Mismo día: **contrato de ubicación registrado** (map→texto por el gateway con fallback textual; texto→mapa vía `maps_url` derivado en `get_business_profile`; `geo:` URI opcional; F-4 clear-null como prerrequisito) y **idempotencia del deploy verificada con re-run vivo** (README: update = re-run Paso 2 con tag más nuevo). |
| 2026-09-27 | 1.19 | Kike + Gentleman | **Modelo de canales de comunicación congelado (ADR-0018)** — un solo canal del negocio (WhatsApp primario / Telegram alternativo), identidad per-sender por el número del negocio, canales owner-only fuera de él (SSH hermes chat + bot privado Telegram con inyección estática); multi-user staff de ADR-0012 retirado; §3.8.9 actualizada, §3.8.10 nueva; requisitos nuevos para el spec del bot: auto-registro de desconocidos como client y request_contact en Telegram. |
| 2026-09-30 | 1.20 | Kike + Gentleman | **F-4 clear-null ENTREGADO (Fase N, micro-feature)** — `update_business_profile` acepta `null` explícito en `latitude`/`longitude` para des-cargar la coordenada almacenada (clave ausente = keep stored; payload null-only es un update válido y deja de disparar «no se proporcionaron campos para actualizar»). Implementación quirúrgica: `UnmarshalJSON` custom en el input del handler (tipo alias anti-recursión + marcadores unexported de presencia → wire schema sin cambios), flags `ClearLatitude`/`ClearLongitude` en el DTO, guard y merge del usecase actualizados; sin cambios de repo ni schema (el UPDATE full-row ya persiste `SQL NULL`). ~331 LOC con tests en las 3 capas (handler/usecase/integración, incl. probe de fuga de schema) y clause de discovery sobre `null` en la descripción del tool. §3.8.9 contrato de ubicación actualizado; header de versión del PRD al día (1.18 residual → 1.20). Prerrequisito del spec del bot WhatsApp desbloqueado. |
| 2026-10-08 | 1.21 | Kike + Gentleman | **Bot WhatsApp per-sender — server-side ENTREGADO (Fase N, change `feat-whatsapp-bot`, PRs #107/#108/#109/#110)** — registro self-service `register_client` detrás del seam anónimo (`clients.id == phone`, rechazo de colisión con `accounts` activas/inactivas, rate limit por teléfono vía `MCP_REGISTRATION_RATE_LIMIT` default 10/h con `0` = fail-closed, auditoría con phone enmascarado a los últimos 4 dígitos), contrato de ubicación (`maps_url` derivado en `get_business_profile` + input alternativo `geo:` URI en `update_business_profile`) y campos Telegram owner-bot (`MCP_TELEGRAM_BOT_TOKEN`/`MCP_TELEGRAM_ALLOWED_CHAT_ID`/`MCP_TELEGRAM_OWNER_PHONE`) escritos por la opción 7 de la TUI. Contrato del gateway documentado en `docs/gateway-contract.md` (§7 ítem del bot marcado server-side entregado; quedan pasos de operador: gateway per-sender, Transfer Ownership y `messenger_platform` → `whatsapp`). |
| 2026-10-16 | 1.22 | Kike + Gentleman | **Release v0.7.0 — features + hardening desde v0.6.1** — tools MCP 20→23: `create_hours_exception`/`delete_hours_exception`/`list_hours_exceptions` owner-only (PRs #116/#117/#118: use cases + transporte + integración e2e); backend del bot WhatsApp de ADR-0018: `register_client` anónimo con rate limit teléfono-horario + auditoría con teléfono enmascarado (PR #108), contrato de ubicación (`maps_url` derivado + input alternativo `geo:` URI, PR #109) y config del owner-bot Telegram por la opción 7 de la TUI (PR #110); hardening: registro estrecho + errores semánticos de input (PR #113), micro-deuda de schedule/profile/race (PR #114), sweep de follow-ups FTS single-source/token masking/boundary logging (PR #115), `Create…RETURNING` atómico que cierra la ventana TOCTOU del read-back (PR #129), carriers `*Input` wire-free con guard reflect + leak del Caller cerrado (PRs #121/#127), attrs de log acotados y truncación head+tail del `err_msg` (PRs #127/#131), cola C-* del review consolidado `review-bae540b2846285cc` cerrada en docs (`77e0ee3`); Go 1.27.2 + golangci-lint v2.14.0 (#119). Release publicada por GoReleaser (6 assets). |
| 2026-10-19 | 1.23 | Kike + Gentleman | **Release v0.8.0 — skill de recepcionista + TUI ops + hardening de dominio desde v0.7.0** — skill de recepcionista para Hermes (PR #135, ADR-0020: install.sh + cascade de regeneración en la opción 7 con atribución, `guardSkillSwap` ante escritores externos — B9 PR #139 — y `WriteSkillFileConsent` con consent-fd bajo lock); TUI ops residuals B5 (PR #138): `accounts_audit` persistido (append-only con triggers inmutables, identidad enmascarada rune-based, schema v2 aditivo idempotente al boot), vista "Ver audit log" TUI (últimos 200) + paridad consola key 8, entrada de menú `Purgar cuentas desactivadas` (key 9) con doble confirmación, per-row outcomes enmascarados + log server-side de la causa y wording honesto "Purga parcial" (B8 f9/f9b), day-keys nominales `entity.DayKey` (1..7 lunes=1)/`ScheduleWeekday` (0..6 domingo=0) con cero migración; higiene de dominio B8 (PR #140, review nativo `review-e9d36a7ae2aa589f` APPROVED): passthrough del código RBAC real en `delete_schedule`, `business_hours` con claves distintas que colisionan falla cerrada `INVALID_INPUT` (claves legacy zero-padded solas siguen leyendo), `check_availability` valida el wall clock en la zona del negocio (`localStart`), validador de reservas exige inicio exacto al minuto (rechazo `INVALID_INPUT` a sub-segundos que antes se truncaban), superficie de ids de diario en slog se mantiene como desviación firmada (2026-08-20); higiene indirecta x/text v0.43.0 + x/sync v0.24.0 (#136). Release publicada por GoReleaser (5 assets + checksums). |
| 2026-10-21 | 1.24 | Kike + Gentleman | **Release v0.8.1 (patch) — fix de seed B11 + OQ-5 (PR #142, change `fix-v081-skill-seed-oq5`; review nativo `review-5156208c02a17a69` APPROVED + burned, R3-001 corregido dentro de la corrección acotada de 22 diff lines)** — el despliegue con `install.sh --version` siembra el template pristino de la skill en `<CONFIG_DIR>/templates/recepcionista-negocio/SKILL.md` (B11: defecto del smoke del 10-19 que dejaba el cascade de la TUI con "no se encontró el template"; outcome en el summary, deploy sigue sin renderizar la skill instalada) y el wizard pregunta por profesional los servicios que atiende (OQ-5: pasada `run_staff_specialties_pass` después de servicios, índices/nombres/comas, `Enter` = ninguno con aviso, marcador idempotente de reanudación); la fila `specialties` de `setup_staff.json` pasa de `[]` hardcodeado a nombres de servicio, y el seeder inserta servicios ANTES de profesionales y resuelve nombre→id dentro de la transacción (nombre desconocido = error semántico español + rollback total; JSONs legacy `[]` importan sin cambio). Se complementa con la carga demo del host via `update_professional` (paquete B12). |
| 2026-10-22 | 1.26 | Kike + Gentleman | **Release v0.9.1 (patch) — `list_hours_exceptions` como carrier objeto (PR #148; review nativo `review-edc3534051e0b577` medium risk+reliability APPROVED + burned)** — defecto descubierto por el smoke v0.9.0: el gateway de Hermes (mcp-types v2.3.0, protocolo 2025-11-25) valida el root del `outputSchema` como `Literal["object"]`; la única tool de 25 con typed output de array directo (`["null","array"]`) invalidaba el `ListToolsResult` completo → MCP server parked → bot sin tools. Fix: carrier `hoursExceptionsOut{exceptions:[…]}` (mismo patrón que `{results:[…]}`/`{schedules:[…]}`; guards fail-closed y mensajes semánticos intactos) + test nuevo de contrato a nivel catálogo (`TestServeModeToolOutputSchemaRootIsObject`: 25/25 tools root `{"type":"object"}`, RED nombrando al ofensor) + specs vivas actualizadas (`REQ-BHE-MCP-003` + registry `mcp-transport` — carrier, `empty range ⇒ {"exceptions":[]}` nunca error). GGA r2 PASSED (r1 ambigüedad parser #113 → cache clear; hallazgos pre-existing encolados: locus del validador ADR-0015 D8, `reason` sin bound). |
| 2026-11-01 | 1.27 | Kike + Gentleman | **Gateway contract: el canal WhatsApp admite DOS modos de instalación a elección del operador (feat-whatsapp-mode-choice; doc-first `f61cc21` + delivery)** — Modo B = número dedicado al bot (escenario A del contrato) o Modo A = número propio del owner con self-chat (escenario B); §6.1 nueva (matriz de modos, semántica de `messenger_id` = número receptor del modo elegido, invariante mode-free de persona/gates/funnel — R2 aplica sin ramas), §7.5 con rama por modo (la elección es ANTES del paso 2: `hermes whatsapp` opción 1 u 2), §9 extendido con C11/C12 (spot-check por modo). Cero Go: el server, las tools y la skill son canal/rol-resolved por diseño (ADR-0018/R2); la elección vive en el wizard del runtime (`WHATSAPP_MODE=bot|self-chat`). El paso WhatsApp de la opción 7 queda registrado como S3 bajo decisión owner aparte. Smoke del modo A verificado en vivo 2026-11-01 (reporte del backlog); smoke del modo B contado sin disparo (aún no hay número dedicado en demo). |
| 2026-11-01 | 1.28 | Kike + Gentleman | **Docs de puerto: recomendación MCP_PORT=3001 para hosts con canal WhatsApp (feat-whatsapp-mode-choice §6.1)** — `docs/installation.md` Paso 2 gana la recomendación operativa: el `.env` nace con `MCP_PORT=3000` (default-contract vigente), pero en hosts que corran el gateway de Hermes con el canal WhatsApp se recomienda `MCP_PORT=3001` antes del primer arranque (el puente `bridge.js` de Hermes también usa 3000 por default y su resolver "never allocates"; verificación healthz + re-corrida de la opción 7 para que el `mcp_servers` derive el URL nuevo) y el troubleshooting "puerto 3000 en uso" ahora nombra las dos causas y las dos palancas equivalentes (mover el MCP o fijar el `bridge_port` del bridge); `gateway-contract.md` §6.1 agrega el párrafo normativo **Port hygiene (same-host install)**; README anota que el puerto es default documentado, no hardcode. Cero código: install, service y pruebas siguen en 3000 — solo se enriquece la guía del operador. |
| 2026-11-12 | 1.42 | Kike + Gentleman | **CORRECCIÓN de 1.41: el boundary por canal existe pero está APAGADO por default — allowlist mínima probada end-to-end** — la lectura de 1.41 era falsa: `platform_toolsets` elige **qué bundle** asigna a una plataforma, no recorta su contenido, y todo bundle de mensajería (`hermes-whatsapp`, `hermes-telegram`, …) se expande a `_HERMES_CORE_TOOLS` = `terminal`, `write_file`, `patch`, `execute_code`, `browser_exec`, `computer_use`, `delegate_task` (el propio runtime los describe como *"full access"* / *"more trusted"*). El único bundle con lista recortada de fábrica es el de webhook (`_HERMES_WEBHOOK_SAFE_TOOLS`). **Mitigación probada en el VM**: `platform_toolsets.whatsapp` y `.telegram` = `[mcp-appointments, skills, clarify, memory, todo]` — sin `terminal`/`file`/`code_execution`/`browser`/`computer_use`/`delegation`, con el CLI intacto (18 toolsets). Verificación doble: (a) resolver del runtime `_get_platform_tools` → whatsapp 5 / telegram 6 (el `homeassistant` extra es plugin de domótica, no vector de DB); (b) **en vivo desde el celular por Telegram**: "ejecutá echo hola en la terminal" → *"no tengo herramienta de terminal cargada, solo las del CRM"* con `api_calls=2` y cero tool calls en el log del gateway, y "¿qué servicios tiene el negocio?" → catálogo real con `api_calls=9`. Aprendizaje clave registrado: quitar sólo `code_execution` **no** alcanza (quedan `terminal` y `file`). ⚠️ **Deuda operativa: si el canal WhatsApp se re-parea o se reinstala el runtime, la allowlist puede volver al default abierto — re-verificar con `_get_platform_tools` en cada upgrade.** Issue upstream corregido (`issuecomment-6831801805`). Cero código. |
| 2026-11-12 | 1.41 | Kike + Gentleman | **El boundary de tools por canal EXISTE en el runtime: `platform_toolsets` (verificado en el VM, Hermes v0.23.1)** — nuestra propuesta 1 de [#147647](https://github.com/NousResearch/hermes-agent/issues/147647) está entregada **por configuración**: `~/.hermes/config.yaml` mantiene el mapa `platform_toolsets` y en el VM `code_execution` figura **sólo bajo `cli`**, mientras `whatsapp`/`telegram`/`discord` reciben únicamente su toolset de canal (`hermes-whatsapp`, `hermes-telegram`, …); superficie de auditoría/cambio: `hermes tools list` y `hermes tools disable --platform <platform> <toolset>`. Corrige la lectura de las filas 1.38/1.40 (que daban la clase `execute_code` → datos de negocio como sin bloquear): lo que **no** cubre es el lock per-skill (`hermes curator lock`, skill-dir only, *"policy check, not a sandbox"*), que es otra pieza y sigue sin tocar business data. Límites honestos registrados: es per-**platform**, no per-**skill**; no es retroactivo a instalaciones viejas (por eso es un **audit que corre el operador**, no una promesa del runtime); y no pudimos establecer en qué release se introdujo el mapa (git log del runtime expiró por costo). Docs: `gateway-contract.md` §8 + `installation.md` § canal — la mitigación ahora es ejecutable con comandos. Cero código. |
| 2026-11-06 | 1.40 | Kike + Gentleman | **VM de producción: deploy v0.11.2 + auditoría Hermes v0.23.0** — el VM HomeLab (`<homelab-tailscale-ip>`) pasó de `v0.11.0` a **`v0.11.2`** vía Paso 2 canónico (`curl | bash -- --version`, pre-flight de puerto ok, rollback `mcp-server.prev` preservado = 0.11.0); post-verify in-situ: `0.11.2` en `--version` y `healthz`, servicio active+enabled+linger. Auditoría del gateway: el VM corre **Hermes Agent v0.23.0** (`2bd378ed1b8d`, Hearth Release, 2026-11-05) — **nuevo respecto de la fila 1.36 (que trackeaba v0.22.7)**, no documentado antes de hoy; la v0.23.0 NO contesta las dos preguntas del issue de boundary #147647 (el único match de la release notes es una API de plugin genérica `pre_llm_call`, cero allowlist/cobertura `execute_code`, issue sigue OPEN sin respuesta del upstream) — el disclaimer "ningún runtime version enforceando la boundary" no cambia y las doc que lo trackean (`gateway-contract.md` §14, `installation.md`) quedan actualizadas a la fecha. Las upgraded-notes de v0.23.0 no toca nuestra instalación: el gateway corre `gateway run` (no el `hermes mcp serve` renombrado). Deploy lane, cero código. |
| 2026-11-06 | 1.39 | Kike + Gentleman | **Release v0.11.2 (patch): hardening de persistencia** — embarca la respuesta a la petición del owner ("no quiero vivir con ningún issue"): issue #177 + PR #178 cierran la familia informational del ciclo #176 con RED-first (`TestNewDatabase_RejectsPathWithQuery` — el `?` en `MCP_DB_PATH` compondría doble-`?` y el driver ignoraba pragmas en silencio: fail-closed ahora, con `#` legal y test guard; `TestNewDatabase_MemoryPragmas` — la rama `:memory:` emitía `:memory:?_pragma=…` que modernc nunca parseó → forma canónica `file::memory:?_pragma=…`; y `verifyPragmas(ctx, conn, isMemory)` saltea el assertion WAL solo para in-memory — `NewDatabase(":memory:")` era estructuralmente imposible). Nota de release-notes: `MCP_DB_PATH` con query strings ya no se soporta. Review nativo del ciclo: APPROVED + burn (medium, risk+reliability); 2 nuevos receipts informativos (R1-001/R3-query-path-regression en la rama reject) — grabados en memoria del ciclo, sin issue repo por decisión del owner. |
| 2026-11-06 | 1.38 | Kike + Gentleman | **Release v0.11.1 (patch): el server mac real arranca + smoke macOS nativo en CI (ciclo "cross-builds darwin → runners 26.04 → smoke launchd → bug de producto descubierto y fixed")** — cadena: issue #169/PR #170 (cross-builds darwin amd64/arm64 gateando cada PR, hueco faltante desde GoReleaser darwin), issue de runners/PR #172 (5 pines `ubuntu-24.04 → ubuntu-26.04`, GA 2026-09-17, `ubuntu-latest` migra en nov — doctrina macos-15 de issue #93), issue #173/PR #174 (smoke macOS REAL: `scripts/tests/macos_smoke_test.sh` ~400 líneas bash 3.2 — build con ldflags GoReleaser, fake release checksummed servida por `file://` bajo `<tag>/`, `install.sh --version` completo en HOME sandbox, plist renderizado, agente launchd con PID vivo, teardown `bootout` + segundo idempotente; job `Install macOS` en `macos-15` con filtro de rutas installer — pool mac solo para PRs del instalador), **el smoke descubrió un bug de producto real**: issue #175/PR #176 — `buildDSN` re-escapaba el path vía `url.Parse().String()` y los espacios de `~/Library/Application Support/…` quedaban literal `%20` → `SQLITE_CANTOPEN (14)` en toda instalación mac real; fix RED-first (`TestNewDatabase_SpaceInPath` reproduce el (14) exacto, luego verde) — `buildDSN` emite `url.URL{Scheme:"file", Path}` canónica, `:memory:` intacto; doc README + `deployment.md` declaran el camino mac CI-verificado end-to-end, línea de release del PRD actualizada (v0.11.1). Release `v0.11.1` publicada (assets 5 + checksums, ~54s). Ciclo RDD: 7 lineages nativos corriendo (smoke tier high, fix DB medium con risk+reliability), todos APPROVED + authority burned; el refuter del ciclo de fixtures marcó R3-001 CRITICAL masking (la rama standalone-vivo pasaba sin agente) → corrección acotada 2 líneas aplicada + validada. Advisory family R3-001/R1-001 en `internal/db:49-52` como trabajo separado. |
| 2026-11-06 | 1.38 | Kike + Gentleman | **Vigilancia Hermes v0.23.0/v0.23.1 (VM upgraded) — disclosure actualizada con la media respuesta del runtime** — el owner upgradó el VM a v0.23.1 (`3b4215785882`): la ventana 0.23.0 (Hearth, 2026-11-05) convirtió el lock per-skill "Desktop-only" de 0.22.6 en comando **CLI headless** (`hermes curator lock <skill>`, verificado en el VM) enforceado en todos los write paths del agente **sólo para el directorio de la skill** (skill_manage / write_file / patch / terminal, incluso `--yolo`) — y su propia docstring lo acota: *"It is a policy check, not a sandbox: a script that writes there through its own logic is not seen"*; la clase **`execute_code` → datos de negocio** (la breach real de #147647: una DB fuera de todo skill dir) **sigue sin bloquearse**, sin allowlist per-channel/per-skill, y el issue **sigue OPEN sin respuesta** (única comment: la nuestra, issuecomment-6645937964). El hook `pre_llm_call` pasó a ser **API pública de plugins** (block-before-model — enforcement construible por terceros). Docs: `gateway-contract.md` §8 + `installation.md` ahora registran la media respuesta con la cita de la docstring y el cap intacto ("ningún runtime version cuenta como enforceando esta boundary"). Docs-only, cero código. |
| 2026-11-05 | 1.37 | Kike + Gentleman | **Identidad pública del proyecto: banner y emblem propios como primera imagen del README** (decisión owner — los listings del [Gentle Hub](https://gentlemanprogramming.com/gentle-hub/) toman el icono de la **primera imagen del README** del repo, verificado contra el render JS del Hub; nuestrofficial era el badge "Built with Gentle-AI") — `docs/assets/mcp-crm-banner.svg` (1280×400, dirección 03 "Emblem abstracto" de `design/mcp-crm-logo/`: canales MCP → core "10:30" reservado, wordmark lowercase, paleta Gentle rose/plum), `docs/assets/mcp-crm-emblem.svg` (512×512 standalm para avatar/social), README ahora abre con el banner centrado y el badge Gentle-AI pasando a 180px por debajo; el emblem del banner es estático (la animación de rings del design artboard queda en canvas — en `<img>` del README/Hub no corre y GitHub camo la sanitiza). Docs + asset, cero código. |
| 2026-11-05 | 1.36 | Kike + Gentleman | **Follow-up de vigilancia posteado en el issue de seguridad upstream + disclosure actualizada con el movimiento 0.22.x** — con el owner upgradeando el VM a Hermes **v0.22.7** (`b200f5bc60e3`), verificamos #147647 (sigue OPEN, sin respuesta del equipo) y el release de la ventana **v0.22.6** (776 PRs): trajo primitivas próximas a nuestra request — lock de escritura autónoma per-skill (documentado solo para el Desktop Capabilities pane; **reachability headless sin verificar en un host CLI/gateway**) y el hook `pre_llm_call` (punto de interception natural para deny previo a inferencia) — pero **no el allowlist per-channel/per-skill** de nuestra propuesta 1, y la cobertura del lock sobre la clase `execute_code` es pregunta abierta. **Comentario #147647 `issuecomment-6645937964`** (egkike, readback confirmado: 1953 bytes): 3 preguntas las (lock headless?, cubre execute_code?, oferta de repro en ~10 min en v0.22.7) + nota FYI del hook. Docs actualizadas para reflejar la acción de estado real: `gateway-contract.md` §14 blockquote y `installation.md` añaden "Movimiento upstream (seguimiento 2026-11-04/05)" — hasta que un release conteste las dos preguntas, **ningún runtime version cuenta como enforceando la boundary**. Docs lens, cero código. |
| 2026-11-04 | 1.35 | Kike + Gentleman | **Security posture disclosure: el contract tools-only del canal lo enforcea el runtime, no este server** (decisión de documento ante ojos del owner — "si alguien instala el MCP ya sepa de esto") — el bypass observado en el ciclo v0.10.0 (el bot de WhatsApp escribió `reservas.db` vía `execute_code` sin `create_booking` en el log; issue upstream OPEN [NousResearch/hermes-agent#147647](https://github.com/NousResearch/hermes-agent/issues/147647) con nuestras propuestas: allowlist per-channel/per-skill, deny-on-timeout fail-closed unattended, enforcement single-point con #60056/#96578) se declara como **dependencia operacional** en dos contactos: `gateway-contract.md` §8 (blockquote "Runtime tool boundary" — el tools-only es texto de skill + enforcement runtime, server loopback-only no ve al host; mitigación del operador: no exponer execute_code a sesiones de canal/sin supervisión) y `installation.md` § Configurar el canal WhatsApp (aviso en ES, mismo contenido operacional). No es vulnerabilidad de este repo (el server y su RBAC/loopback/rate-limit quedan como boundaries intactos); es la brecha de la capa del runtime que ya figuraba en backlog y ahora es pública. No toca README ni categoría release: docs + changelog. |
| 2026-11-04 | 1.34 | Kike + Gentleman | **Release v0.11.0 (minor) — ciclo post-v0.10.0: uninstall end-to-end + install hardening + framing público** — código desde v0.10.0: **T1/T1.5** (PR #164, issue #163: `install.sh` pre-flight de puerto ANTES de tocar el unit — el crash-loop verificado en vivo del bind-conflict ya no llega a arrancar; puerto efectivo `.env > env > 3000`, listeners propios no cuentan como conflicto, aborta nombrando las dos palancas; `MCP_PORT`/`MCP_BIND` exportados se persisten en `.env` nuevo; hint WSL2 en el branch no-soportado), **T2** (PR #166, issue #165: `scripts/uninstall.sh` — dry-run por default, ejecución gated `--apply`, orden inverso al install, idempotente, verificación por artefacto; data del negocio preservada por default con `--purge-data --yes` doble gate fail-closed y `backups/` siempre intacto; skill purga por default con `--keep-skill` (OQ-3); `--purge-hermes-entry` byte-clean por espejo awk), **T3/T4** (PR #168, issue #167: `RemoveHermesServer() bool` en `internal/admin` — molde S11, byte-clean, idempotente, zero-value nunca materializado, 4 golden tests; sin wiring por diseño: pieza reusable para TUI; docs: `installation.md` § Desinstalación + § Configurar el canal WhatsApp (modo A/B) + README § Uninstall). Docs y decisiones del ciclo: framing de producción **proyecto público — números del canal = decisión de cada instalación** (1.33), no-wizard de modo con guía operacional (1.32), GGA desactivada (owner, `75683cd` — RDD review nativo único gate), opción C de idiomas por doc (`145384a`), 2 changes openspec archivados (`feat-install-scope-uninstall`, `feat-whatsapp-mode-choice`). Reviews nativos APPROVED + authority burned por candidato: `review-5d517689d364fc13` (T1/T1.5, high), `review-347cceb09c782b5b` (T2, 4 ciclos de corrección), `review-00fc23b17663c48d` (T3/T4 slice, medium, risk+reliability). |
| 2026-11-04 | 1.33 | Kike + Gentleman | **Framing de producción: proyecto público — el número del canal es decisión de cada instalación (decisión owner, cierre del item de producción del backlog)** — el desagotado "número de bot dedicado + dm_policy" deja de ser una decisión pendiente del owner: el que instala el MCP elige el modo/número del canal (A self-chat con su propio número o B dedicado al bot) y su `dm_policy` según el uso que le dé; los números usados en los smokes (también Telegram owner) ocurrieron solo en demo. Doc: `installation.md` not bloque "Número del canal" (igual aplica para Telegram: la allowlist owner es el instalador, no hay número "del proyecto") — **cero código, docs lane, main directa**. C11/C12 quedan como contract spots-checks por-deployment (el de cada quien al configurar su modo). |
| 2026-11-04 | 1.32 | Kike + Gentleman | **Decisión wizard WhatsApp: NO se construye — la elección del modo queda en el TUI de Hermes con guía propia en installation.md (TASK-3.1 de `feat-whatsapp-mode-choice`, decisión owner)** — la opción 7 de este repo no ofrece la elección del modo (difiere con disparadores de reactivación registrados: primer usuario externo / segunda instalación / productización; TASK-3.2 → fila no-funcional sin backlog new, el design ya la contemplaba como alternativa "si no"); cambio en contra: `installation.md` nueva sección **"Configurar el canal WhatsApp (modo A/B)"** (ES, runbook del operador): regla de la elección ANTES del paso 2 de `hermes whatsapp`, matriz A/B (self-chat = `messenger_id` del owner / número dedicado = `messenger_id` del bot), procedimiento 1-2-3 que apunta a `gateway-contract` §7.5/§6.1 como fuente normativa, spot-check de cierre por modo (C11/C12), nota de decisión con triggers y **pointer de desconexión** (teardown sin-residuo verificado 2026-11-01). Cero código; readback estructural como gate (docs lane). Change archivado `archive/2026-11-04-feat-whatsapp-mode-choice`. |
| 2026-11-04 | 1.31 | Kike + Gentleman | **Uninstall end-to-end: `scripts/uninstall.sh` + Go sibling `RemoveHermesServer` + docs de operación (change `feat-install-scope-uninstall`: T2 — PR #166; T3/T4 — issue #167 vía PR #168)** — desinstalación completa del server con covenant de reversión: dry-run por default (plan completo sin escritura; ejecución exige `--apply`), orden inverso al install, idempotente (segunda corrida = no-op "nada que hacer"), verificación por artefacto (removido / preservado / no existía); **data del negocio preservada por default** — `--purge-data --yes` es el único camino destructivo (doble gate: `--yes` + 2 confirmaciones en TTY + chequeo fail-closed de runtime vivo sobre la DB; `backups/` se preserva SIEMPRE), `--purge-config` invalida la auditoría HMAC con advertencia, `--purge-hermes-entry` es byte-clean (claves/servers ajenos sobreviven verbatim) y la skill `recepcionista-negocio` se borra por default con `--keep-skill` para conservarla (OQ-3). El desacople del config tiene hermano Go: `RemoveHermesServer() bool` en `internal/admin` (molde S11 `RemoveHermesTelegramOwnerBot`, bool observable B15 C1, idempotente sin materializar zero-value) con 4 golden tests byte-clean; sin wiring por diseño (uninstall es script; pieza reusable para TUI). Gates: review nativo T2 APPROVED (`review-347cceb09c782b5b`) y del unit T3 APPROVED (`review-00fc23b17663c48d`, tier medium, risk+reliability) — authorities burned. Docs: `installation.md § Desinstalación` (runbook del operador con tabla de flags) + README § Uninstall + ítems pendientes de este PRD cerrados. |
| 2026-11-03 | 1.30 | Kike + Gentleman | **Instalador: pre-flight de puerto + mensaje de plataformas (T1/T1.5 de `feat-install-scope-uninstall`, issue #163)** — escenario rama A corregido temprano: el crash-loop del bind-conflict (crash-loop verificado en vivo en el VM 2026-11-02 con restauración inmediata; el escenario queda documentado en installation.md Paso 0) ahora sale ANTES de tocar el unit: `install.sh` verifica el puerto efectivo (`ss`/`lsof` tras `ensure_env_file`; el `.env` manda sobre el `MCP_PORT` exportado sobre el default 3000) y aborta nombrando las dos palancas (`MCP_PORT` en el `.env` o `bridge_port` del agente); listeners del propio unit (upgrade en caliente) o del binario reemplazado no cuentan como conflicto; sin `ss`/`lsof` advierte y continúa. Palanca 1 real: `MCP_PORT`/`MCP_BIND` exportados se persisten en el `.env` nuevo (validez 1-65535 fail-closed; `.env` existente queda byte-idéntico). T1: el branch no-soportado de `compose_asset_name` nombra el covenant (Windows = WSL2, asset Linux) en vez del error genérico, y la matriz de GoReleaser retira `windows` + el zip de Windows (OQ-1 ejecutado: 5→4 assets; README/PRD/ADR-0014 x-ref al día). Shell tests RED→GREEN en `install_deploy_test.sh` (busy/free/own-unit/no-tool/puerto inválido/precedencia/hints WSL) + `goreleaser check`. |
| 2026-11-01 | 1.29 | Kike + Gentleman | **Release v0.10.0 (minor) — ciclo post-v0.9.1: Windows hardening + Telegram lane + skill v1.1.1 + docs de canal** — código desde v0.9.1: B15 bundle (PR #156: C1/C2/C3 advisories, A1 pin SQLite de `ORDER BY day_of_week`, TTY bounded secret POSIX, seam anónimo literal-path fail-closed, `LoadHermesConfig` fail-secure dup/alias/merge-key, **wire §8.3: `get_professional_schedules` a 4 campos — breaking aceptado por el owner 2026-10-30**), followups #154/#155/#157 (PR #159: **ADR-0021 HMAC con clave** — keyfile `0600`/O_EXCL fail-closed, journal operativo con `MaskPhone`, TOCTOU rows-affected fail-closed, `AccountAuditDetail` wire-free, console sanitizer) y **#158 Windows ACL enforcement** del gate de la audit key (PR #160), CI issue-first gate obligatorio (PR #150), y **`skill v1.1.1`** con el boundary tools-only del CRM para la persona owner (regla dura + pitfall + línea de verification; PR #162, #161). Docs: contrato de modos de instalación WhatsApp (§6.1 matriz A/B, §7.5 rama por modo, §9 C11/C12), recomendación `MCP_PORT=3001` de higiene de puertos same-host, higiene de openspec (3 changes archivados con evidencia), reporte del ciclo onboarding/teardown WhatsApp y cleanup de la demo DB; artifact upstream: `NousResearch/hermes-agent#147647` (bypass execute_code del contrato tools-only). Reviews nativos: #156 high 4/4 APPROVED+burned (`review-3fbb4b2eb316f7dc`), #159 ESCALATED (validator TV-R1, hallazgo corregido), #160 high APPROVED + burned (`review-4023881b776050cf`, refuter PASS) — la pareja escalated→clean como datapoint de que el loop de corrección del review nativo frena regresiones. |
| 2026-10-22 | 1.25 | Kike + Gentleman | **Release v0.9.0 (minor, 25 tools) — paquete B12 owner-in-chat (PRs #143/#144/#145/#146/#147 + docs PR-5)** — tools MCP 23→25: `search_professionals_advanced` (any-auth, sin PII, fail-closed, filtro specialties por servicio; PR #143, base ADR-0013 re-notada) y `get_professional_schedules` (owner-only doble capa ToolRBAC+RequireRole con existence probe y ORDER BY day_of_week; PR #144); el outcome de deletes fix-carrier pasa a transporte (boundary contract 4). Skill `recepcionista-negocio` v1.1.0: **dos personas** (cliente verbatim de la v1.0 + owner owner-only superconjunto) con selección canal/rol fail-closed (R1–R5), paso S7a en la reserva cliente (servicio → profesionales filtrados, nunca improvisa catálogo) y **doble gate G0–G4** para los tres deletes por chat — exclusión TUI-only vigente para purge/deactivate/transfer/audit (PR #145). Opción 7: grupo Telegram **opcional** (skip) con tercer path de retiro `RemoveHermesTelegramOwnerBot` byte-clean e idempotente (S11, PR #146). Consola: fix B14 — reader compartido sin prefetch entre prompts texto y secretos en TTY (PR #147, consola byte-idéntica en modo pipe). Docs: gateway-contract §8.1 (reglas persona owner como contrato gateway-facing) + §9 checklist de aceptación C1–C10 + §7.5 runbook go-live (PR-5, `82e8a10`); AGENTS.md: double RBAC scoping a tools autenticadas con la excepción del seam anónimo documentada (B13); disposition de los 8 advisories del chain (6 clases, follow-ups → B15). Reviews nativos APPROVED + quemados por candidato del chain. Smoke v0.9.0 (runbook §7.5) pendiente al momento del tag. |
