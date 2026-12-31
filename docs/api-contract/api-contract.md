# VoltX Unified API Contract (REST, MQTT, WebSocket)

- **Version:** `1.0.0`
- **Architecture:** 10 FastAPI Microservices behind Nginx Reverse Proxy (Air-Gapped LAN + Local CA TLS)
- **Data Isolation:** 9 isolated PostgreSQL 16 + TimescaleDB 2.16.1 schemas; `simulation-service` is stateless. Zero cross-schema SQL access; all inter-service reads/writes use REST or MQTT defined below.

---

## 1. Global Conventions & Security

### 1.1 Base URLs (via Nginx Reverse Proxy)
| Protocol | Endpoint | Notes |
| :--- | :--- | :--- |
| REST API | `https://voltx.local/api/v1/{service}/...` | TLS 1.3 signed by Local CA |
| WebSocket | `wss://voltx.local/ws/{channel}` | JWT passed via `Sec-WebSocket-Protocol` or first auth frame |
| MQTT Broker | `mqtts://mosquitto:8883` | mTLS / Username+Password + per-service ACL |

### 1.2 Standard Request & Response Headers
- `Authorization: Bearer <access_jwt>` (required on all non-public endpoints)
- `Content-Type: application/json`
- `X-Request-ID: <uuid>` (propagated across internal hops for tracing)
- `Idempotency-Key: <uuid>` (supported on state-changing `POST` endpoints: `lock`, `submitKey`, `raiseAlert`, `compile`, `registrations`)

### 1.3 RBAC Roles
| Role Claim | Scope |
| :--- | :--- |
| `SystemAdmin` | User management, topology edits, model switching, runtime config, audit logs, simulation |
| `PlantOperator` | Monitoring dashboard, operator LOTO lock/unlock, Dual-Key (Operator key), alert resolution |
| `MaintenanceEngineer` | Monitoring dashboard, maintenance LOTO lock/unlock, Dual-Key (Maintenance key), 3-strike inspection, root-cause & spare logging |
| `ShiftSupervisor` | Read-only monitoring, shift handover compilation & export (PDF/CSV) |
| `InternalService` | Service-to-service token / mTLS identity for internal calls only |

### 1.4 Standard Error Envelope & Status Codes
```json
{
  "error": {
    "code": "LOTO_DUPLICATE_USER_KEY",
    "message": "The same user cannot submit both dual-key confirmations for one LOTO session.",
    "details": {
      "breaker_id": "6f1b8c2a-3b4d-4e5f-8a9b-1c2d3e4f5a6b",
      "loto_session_id": "1a2b3c4d-5e6f-7a8b-9c0d-1e2f3a4b5c6d"
    },
    "request_id": "9f8e7d6c-5b4a-3210-fedc-ba9876543210",
    "timestamp": "2026-12-31T02:00:00Z"
  }
}
```

| HTTP Status | Usage |
| :---: | :--- |
| `200 OK` | Successful read, update, or idempotent replay |
| `201 Created` | Resource persisted (`users`, `alerts`, `loto_sessions`, `shift_handover_reports`) |
| `202 Accepted` | Async job accepted (`simulation/runs`, `diagnostics/benchmarks`) |
| `400 Bad Request` | Malformed syntax or invalid query parameter |
| `401 Unauthorized` | Missing, expired, invalid, or blocklisted JWT |
| `403 Forbidden` | Valid JWT but insufficient RBAC role (e.g., wrong LOTO role per FR-12.1/12.2) |
| `404 Not Found` | Resource UUID not found |
| `409 Conflict` | DB uniqueness/state violation (open LOTO session, duplicate dual-key user/role, duplicate `alerts.event_id`, duplicate username/email) |
| `422 Unprocessable Entity` | Domain rule failure (e.g., feeder capacity exceeded, missing `captured_at`, invalid `provenance`) |
| `503 Service Unavailable` | Downstream dependency unreachable or circuit breaker open |

### 1.5 Pagination & Provenance Defaults
- Paginated list endpoints accept `limit` (default `50`, max `500`) and `offset` (default `0`), returning `{ "items": [...], "total": 120, "limit": 50, "offset": 0 }`.
- Data endpoints in Telemetry, Diagnostics, Localization, and Notification accept `provenance=live|sim` (default `live`).

---

## 2. REST API Contract (10 Services)

### 2.1 User Service (`:8001`, Schema: `user_db`)
| Method & Path | Operation | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `POST /api/v1/auth/login` | Authenticate user | Public | `{ username, password }` | `200` `{ access_token, refresh_token, token_type, expires_in, role }` | `401`, `403` |
| `POST /api/v1/auth/refresh` | Rotate access token | Public (Refresh JWT) | `{ refresh_token }` | `200` `{ access_token, expires_in }` | `401` |
| `POST /api/v1/auth/logout` | Revoke token (`token_blocklist`) | Authenticated | `{ refresh_token? }` | `200` `{ revoked: true }` | `401` |
| `POST /api/v1/auth/password-reset/request` | Trigger reset alert via Notification REST | Public | `{ email }` | `202` `{ accepted: true }` | `400` |
| `POST /api/v1/auth/password-reset/confirm` | Complete reset | Public | `{ reset_token, new_password }` | `200` `{ updated: true }` | `400`, `401` |
| `GET /api/v1/users` | List accounts | `SystemAdmin` | `?role=&status=&limit=&offset=` | `200` Paginated `UserAccount[]` | `401`, `403` |
| `POST /api/v1/users` | Create user | `SystemAdmin` | `{ username, email, password, role }` | `201` `UserAccount` | `403`, `409`, `422` |
| `PATCH /api/v1/users/{user_id}/role` | Update role | `SystemAdmin` | `{ role }` | `200` `UserAccount` | `403`, `404`, `422` |
| `PATCH /api/v1/users/{user_id}/status` | Activate / suspend | `SystemAdmin` | `{ status }` | `200` `UserAccount` | `403`, `404`, `422` |

### 2.2 Topology Service (`:8002`, Schema: `topology_db`)
| Method & Path | Operation | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET /api/v1/topology/graphs/{area_id}` | Fetch active DAG | Authenticated, `InternalService` | `?version=` | `200` `{ graph_id, area_id, version, nodes: TopologyNode[] }` | `404` |
| `POST /api/v1/topology/graphs` | Create graph version | `SystemAdmin` | `{ area_id, nodes: [...] }` | `201` `TopologyGraph` | `403`, `422` |
| `GET /api/v1/topology/nodes` | Query nodes | Authenticated, `InternalService` | `?graph_id=&node_type=&parent_id=&status=` | `200` `TopologyNode[]` | `400` |
| `GET /api/v1/topology/nodes/{node_id}` | Get node & ratings | Authenticated, `InternalService` | Path `node_id` | `200` `TopologyNode` | `404` |
| `POST /api/v1/topology/nodes` | Add node to DAG | `SystemAdmin` | `{ graph_id, parent_id?, node_type, name, status, ...type_fields }` | `201` `TopologyNode` | `403`, `409`, `422` |
| `PATCH /api/v1/topology/nodes/{node_id}` | Update node attributes | `SystemAdmin` | Partial `TopologyNode` | `200` `TopologyNode` | `403`, `404`, `422` |
| `DELETE /api/v1/topology/nodes/{node_id}` | Remove leaf node | `SystemAdmin` | Path `node_id` | `200` `{ deleted: true }` | `403`, `404`, `409` |
| `POST /api/v1/topology/feeders/{feeder_id}/registrations` | Request machine load allocation (FIFO queue if full) | `SystemAdmin`, `MaintenanceEngineer` | `{ machine_id, load_kva }` | `201` `{ status: "APPROVED" \| "QUEUED", request_id?, current_load_kva }` | `404`, `422` |
| `GET /api/v1/topology/feeders/{feeder_id}/registrations` | List FIFO registration queue | Authenticated | Path `feeder_id` | `200` `RegistrationRequest[]` | `404` |
| `POST /api/v1/topology/registrations/{request_id}/process` | Admit next eligible queued request | `SystemAdmin`, `MaintenanceEngineer` | Path `request_id` | `200` `{ admitted: true, current_load_kva }` | `404`, `409`, `422` |

### 2.3 Admin Service (`:8003`, Schema: `admin_db`)
Matches `SystemAdminController` (`ISystemAdmin`) and `ActiveConfigController` (`IActiveConfig`).

| Method & Path | Controller Method | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `PUT /api/v1/admin/model` | `switchModel(type)` | `SystemAdmin` | `{ model_type: "ISOLATION_FOREST" \| "AUTOENCODER" \| "HYBRID" }` | `200` `SystemConfig` (increments `version` + broadcasts MQTT) | `403`, `422` |
| `PUT /api/v1/admin/config` | `updateConfig(key, value)` | `SystemAdmin` | `{ key: "sensitivity" \| "window_length_sec" \| "severity_map", value }` | `200` `SystemConfig` (increments `version` + broadcasts MQTT) | `403`, `422` |
| `GET /api/v1/admin/config` | `getActiveConfig()` | `SystemAdmin`, `ShiftSupervisor` | — | `200` `SystemConfig` | `401`, `403` |
| `GET /api/v1/admin/audit-log` | `getAuditLog(filter)` | `SystemAdmin` | `?actor_id=&from=&to=&limit=&offset=` | `200` Paginated `AuditEntry[]` | `403` |
| `GET /api/v1/admin/health` | `getHealth()` | `SystemAdmin` | `?from=&to=` | `200` `HealthMetrics` (`messages_per_sec`, `latency_p50_ms`, `latency_p95_ms`, `captured_at`) | `403` |
| `GET /api/v1/admin/internal/active-model` | `getActiveModel()` | `InternalService` | — | `200` `{ version, active_model }` | `401`, `403` |
| `GET /api/v1/admin/internal/active-config` | `getActiveConfig()` | `InternalService` | — | `200` `ConfigSnapshot` | `401`, `403` |

### 2.4 Telemetry Service (`:8004`, Schema: `telemetry_db`)
| Method & Path | Operation | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET /api/v1/telemetry/nodes/{node_id}/rms` | Query RMS frames or TimescaleDB `time_bucket` aggregates | Authenticated, `InternalService` | `?from=&to=&bucket=&provenance=live&limit=` | `200` `RmsFrame[]` | `400`, `404` |
| `GET /api/v1/telemetry/windows/{window_id}` | Get window metadata & frames | Authenticated, `InternalService` | Path `window_id` | `200` `{ window_id, node_id, provenance, started_at, frames: RmsFrame[] }` | `404` |
| `GET /api/v1/telemetry/waveforms/{waveform_id}` | Fetch high-rate waveform (`captured_at` required for chunk pruning) | Authenticated, `InternalService` | `?captured_at=<ISO8601>` (required) | `200` `WaveformWindow` | `400`, `404`, `422` |
| `GET /api/v1/telemetry/waveforms/{waveform_id}/signature` | Fetch FFT/harmonic signature | Authenticated, `InternalService` | `?captured_at=<ISO8601>` (required) | `200` `HarmonicSignature` | `400`, `404`, `422` |
| `GET /api/v1/telemetry/nodes/health` | List edge node heartbeat status | Authenticated, `InternalService` | `?status=ONLINE\|OFFLINE` | `200` `EdgeNodeHealth[]` | `401` |

### 2.5 Diagnostics Service (`:8005`, Schema: `diagnostics_db`)
| Method & Path | Operation | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET /api/v1/diagnostics/events` | List detected fault events | Authenticated, `InternalService` | `?asset_id=&severity=&event_class=&provenance=live&from=&to=&limit=&offset=` | `200` Paginated `FaultEvent[]` | `400` |
| `GET /api/v1/diagnostics/events/{event_id}` | Get fault event + explainability `features` | Authenticated, `InternalService` | Path `event_id` | `200` `FaultEvent` (includes `telemetry_window_id`, `waveform_id`, `waveform_captured_at`, `features`) | `404` |
| `POST /api/v1/diagnostics/benchmarks` | Trigger model benchmark on a dataset split | `SystemAdmin` | `{ split_id, provenance: "sim", model_names: [...] }` | `202` `{ report_id, status: "RUNNING" }` | `403`, `422` |
| `GET /api/v1/diagnostics/benchmarks` | List benchmark reports | `SystemAdmin`, `MaintenanceEngineer` | `?provenance=&limit=&offset=` | `200` Paginated `BenchmarkReport[]` | `403` |
| `GET /api/v1/diagnostics/benchmarks/{report_id}` | Fetch benchmark metrics | `SystemAdmin`, `MaintenanceEngineer` | Path `report_id` | `200` `BenchmarkReport` | `404` |

### 2.6 Localization Service (`:8006`, Schema: `localization_db`)
Exposes `IVirtualLocalization` consumed by Operations Service and UI.

| Method & Path | Operation | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET /api/v1/localization/suspects` | `getSuspects(branchId)` | Authenticated, `InternalService` | `?branch_id=<uuid>&provenance=live` | `200` `Suspect[]` ordered by `confidence DESC` | `400`, `404` |
| `GET /api/v1/localization/faults/active` | `getActiveFaults()` | Authenticated, `InternalService` | `?provenance=live` | `200` `LocalizationResult[]` with nested `suspects` | `401` |
| `GET /api/v1/localization/results/{event_id}` | Lookup localization by fault `event_id` | Authenticated, `InternalService` | Path `event_id` | `200` `LocalizationResult` | `404` |
| `GET /api/v1/localization/virtual-sensors` | Query soft-sensor machine estimates | Authenticated | `?area_id=&machine_id=&provenance=live&from=&to=&limit=` | `200` `VirtualSensorEstimate[]` | `400` |

### 2.7 Control Service (`:8007`, Schema: `control_db`)
Matches `StateControlController` (`IStateControl`) and `IStrikeCounter`. Role claims verified locally via PyJWT (`403 Forbidden` on wrong role per FR-12.1/12.2).

| Method & Path | Controller Method | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET /api/v1/control/breakers/{breaker_id}/state` | `getState(breakerId)` | Authenticated, `InternalService` | Path `breaker_id` | `200` `{ breaker_id, status, locked_by, active_session_id?, confirmations_count, updated_at }` | `404` |
| `GET /api/v1/control/breakers/locked` | `listLocked()` | Authenticated, `InternalService` | — | `200` `BreakerState[]` | `401` |
| `POST /api/v1/control/breakers/{breaker_id}/lock` | `lock(breakerId)` | `PlantOperator`, `MaintenanceEngineer`, `SystemAdmin` | `{ lock_type: "OPERATOR" \| "MAINTENANCE", reason }` | `200` `BreakerState` (opens `loto_sessions`, appends `loto_audit_entries`, publishes MQTT + WS) | `403`, `404`, `409` |
| `POST /api/v1/control/breakers/{breaker_id}/unlock` | `unlock(breakerId)` | `PlantOperator`, `MaintenanceEngineer`, `SystemAdmin` | `{ reason }` | `200` `BreakerState` (closes open `loto_sessions` when permitted by state) | `403`, `404`, `409` |
| `POST /api/v1/control/breakers/{breaker_id}/keys` | `submitKey(breakerId)` | `PlantOperator`, `MaintenanceEngineer` | `{ reason? }` | `200` `{ breaker_state, session_id, keys_confirmed, unlocked: boolean }` | `403`, `404`, `409` |
| `POST /api/v1/control/branches/{branch_id}/inspection` | `logInspection(branchId)` | `MaintenanceEngineer` | `{ notes }` | `200` `TripRecord` (`inspection_logged: true`, resets `consecutive_trips`) | `403`, `404` |
| `GET /api/v1/control/breakers/{breaker_id}/audit` | Read LOTO transition log | `SystemAdmin`, `ShiftSupervisor`, `MaintenanceEngineer` | `?from=&to=&limit=&offset=` | `200` Paginated `LOTOAuditEntry[]` | `403`, `404` |

**LOTO Conflict Rules (`409 Conflict`):**
- `lock`: Rejected if an open session (`closed_at IS NULL`) already exists for `breaker_id` (`uq_loto_sessions_one_open`).
- `submitKey`: Rejected if `breaker` is not in `DUAL_KEY_SAFETY_LOCKED`, or if the same `user_id` already confirmed (`uq_key_confirmations_session_user`), or if the caller's `role` already confirmed (`uq_key_confirmations_session_role`).
- `unlock`: Rejected if breaker is in `DUAL_KEY_SAFETY_LOCKED` without both valid distinct-user keys, or if locked by another role's exclusive lock.

### 2.8 Notification Service (`:8008`, Schema: `notification_db`)
Matches `NotificationController` (`INotification`).

| Method & Path | Controller Method | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `POST /api/v1/notifications/alerts` | `raiseAlert(request)` | `InternalService`, `SystemAdmin` | `{ event_id?, machine_id?, branch_path, fault_class, confidence?, feeder_impact?, provenance, message, recipient? }` | `201` `Alert` (runs `SeverityMapper`, `WordingGuard`, `AlertDispatcher`) | `403`, `409`, `422` |
| `GET /api/v1/notifications/alerts` | `getQueue(filter)` | Authenticated, `InternalService` | `?status=OPEN\|RESOLVED&severity=&provenance=live&machine_id=&from=&to=&limit=&offset=` | `200` Paginated `Alert[]` | `400` |
| `PUT /api/v1/notifications/alerts/{alert_id}/resolve` | `resolve(alertId, note)` | `PlantOperator`, `MaintenanceEngineer`, `SystemAdmin`, `InternalService` | `{ note }` | `200` `Alert` (`status: "RESOLVED"`, sets `resolved_by`, `resolved_at`) | `403`, `404`, `409` |
| `GET /api/v1/notifications/alerts/{alert_id}/deliveries` | `getDeliveries(alertId)` | Authenticated | Path `alert_id` | `200` `DeliveryLog[]` (up to 3 retry attempts; `sent_at` is `null` on failure) | `404` |

### 2.9 Operations Service (`:8009`, Schema: `operations_db`)
Matches `DashboardController` (`IMonitoringDashboard`) and `ShiftHandoverController` (`IShiftHandover`).

| Method & Path | Controller Method | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET /api/v1/operations/dashboard` | `getView(role)` | Authenticated | `?provenance=live` | `200` `DashboardView` (`role`, `widgets`, `locked_breakers`, `active_alerts`, `suspects`, `refreshed_at`) | `401` |
| `GET /api/v1/operations/incidents` | `getIncidents(filter)` | Authenticated | `?status=&severity=&provenance=live&limit=&offset=` | `200` Paginated `Alert[]` enriched with localization suspects | `400` |
| `PUT /api/v1/operations/breakers/{breaker_id}/lock` | `setBreakerLock(breakerId, locked)` | `PlantOperator`, `MaintenanceEngineer`, `SystemAdmin` | `{ locked: boolean, lock_type?, reason }` | `200` `BreakerState` (delegates to Control Service) | `403`, `404`, `409` |
| `POST /api/v1/operations/handover/compile` | `compile(shiftStart)` | `ShiftSupervisor`, `PlantOperator`, `SystemAdmin` | `{ shift_start, shift_end? }` | `201` `ShiftHandoverReport` | `403`, `422` |
| `GET /api/v1/operations/handover/{report_id}/export` | `export(reportId, format)` | `ShiftSupervisor`, `PlantOperator`, `MaintenanceEngineer`, `SystemAdmin` | `?format=pdf\|csv` | `200` Binary stream (`application/pdf` or `text/csv`) | `400`, `404` |
| `POST /api/v1/operations/root-causes` | `logRootCause(alertId, cause)` | `MaintenanceEngineer`, `SystemAdmin` | `{ alert_id, ai_prediction, verified_cause }` | `201` `RootCauseRecord` (also closes alert via `INotification.resolve`) | `403`, `404`, `422` |
| `POST /api/v1/operations/spares` | `logSpare(alertId, item, qty)` | `MaintenanceEngineer`, `SystemAdmin` | `{ alert_id, item, quantity, kind }` | `201` `SpareConsumption` | `403`, `404`, `422` |

### 2.10 Simulation Service (`:8010`, Stateless)
| Method & Path | Operation | Allowed Roles | Request / Query | Response | Errors |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `GET /api/v1/simulation/scenarios` | List built-in fault & load scenarios | `SystemAdmin`, `MaintenanceEngineer` | — | `200` `ScenarioDefinition[]` | `403` |
| `POST /api/v1/simulation/runs` | Start continuous synthetic stream on `sim/+` | `SystemAdmin`, `MaintenanceEngineer` | `{ scenario_id, area_id, duration_sec, speed_factor }` | `202` `{ run_id, status: "RUNNING", provenance: "sim" }` | `403`, `409`, `422` |
| `GET /api/v1/simulation/runs/{run_id}` | Check simulation run progress | `SystemAdmin`, `MaintenanceEngineer` | Path `run_id` | `200` `{ run_id, status, frames_published, started_at }` | `404` |
| `DELETE /api/v1/simulation/runs/{run_id}` | Stop active run | `SystemAdmin`, `MaintenanceEngineer` | Path `run_id` | `200` `{ run_id, status: "STOPPED" }` | `404` |
| `POST /api/v1/simulation/inject` | Inject one-shot fault burst on `sim/+` | `SystemAdmin`, `MaintenanceEngineer` | `{ node_id, fault_class, severity_hint, duration_ms }` | `202` `{ injected: true, provenance: "sim" }` | `403`, `422` |

---

## 3. MQTT Asynchronous Messaging Contract (`mqtts://mosquitto:8883`)

### 3.1 Topic Registry & Mosquitto ACL Matrix
| Topic Pattern | Publisher (Write ACL) | Subscribers (Read ACL) | QoS | Retain | Purpose |
| :--- | :--- | :--- | :---: | :---: | :--- |
| `live/{node_id}/rms` | ESP32 Edge Nodes | Telemetry | `1` | `false` | 1 Hz PZEM-004T RMS readings |
| `live/{node_id}/waveform` | ESP32 Edge Nodes | Telemetry | `1` | `false` | High-rate ADC current/voltage waveform bursts |
| `live/{node_id}/heartbeat` | ESP32 Edge Nodes | Telemetry | `0` | `true` | Edge health heartbeat + LWT `OFFLINE` |
| `sim/{node_id}/rms` | Simulation Service | Telemetry | `1` | `false` | Synthetic RMS stream (strictly isolated from `live/+`) |
| `sim/{node_id}/waveform` | Simulation Service | Telemetry | `1` | `false` | Synthetic waveform bursts |
| `voltx/telemetry/{provenance}/{node_id}/window` | Telemetry | Diagnostics, Localization | `1` | `false` | Closed window + harmonic signature ready for inference |
| `voltx/diagnostics/{provenance}/{asset_id}/events` | Diagnostics | Localization, Notification, Control (overload trips) | `1` | `false` | Detected `FaultEvent` |
| `voltx/diagnostics/{provenance}/{machine_id}/normal` | Diagnostics | Notification | `1` | `false` | Healthy window signal for Auto-Resolution (`N=3`) |
| `voltx/loto/{breaker_id}/state` | Control | Telemetry, Diagnostics, Operations | `1` | `true` | Authoritative breaker LOTO state cache |
| `voltx/config/active` | Admin | Diagnostics, Notification | `1` | `true` | Active `ConfigSnapshot` broadcast on model/config update |
| `voltx/dlq/{service}` | Telemetry, Diagnostics, Notification | Admin (monitoring) | `1` | `false` | Dead-letter queue for schema-invalid or poisoned messages |

### 3.2 Canonical MQTT JSON Payloads

#### A. RMS Frame (`live/{node_id}/rms` & `sim/{node_id}/rms`)
Deduplicated in `telemetry_db.rms_frames` via `UNIQUE (node_id, seq, timestamp)` with `ON CONFLICT DO NOTHING`.
```json
{
  "node_id": "2c8d7a10-4b23-4f19-a9e1-3e5c7b8a9d01",
  "seq": 40219,
  "timestamp": "2026-12-31T02:01:15.000Z",
  "provenance": "live",
  "voltage": 221.4,
  "current": 14.85,
  "power_w": 3180.5,
  "energy_kwh": 142.318,
  "frequency_hz": 50.01,
  "power_factor": 0.967
}
```

#### B. Waveform Window (`live/{node_id}/waveform` & `sim/{node_id}/waveform`)
Deduplicated in `telemetry_db.waveform_windows` via `UNIQUE (node_id, seq, captured_at)` with `ON CONFLICT DO NOTHING`.
```json
{
  "node_id": "2c8d7a10-4b23-4f19-a9e1-3e5c7b8a9d01",
  "seq": 815,
  "captured_at": "2026-12-31T02:01:15.000Z",
  "provenance": "live",
  "sample_rate_hz": 4000,
  "samples": [0.12, 1.84, 3.41, 4.92]
}
```

#### C. Fault Event (`voltx/diagnostics/{provenance}/{asset_id}/events`)
```json
{
  "event_id": "8a1b2c3d-4e5f-6a7b-8c9d-0e1f2a3b4c5d",
  "asset_id": "2c8d7a10-4b23-4f19-a9e1-3e5c7b8a9d01",
  "telemetry_window_id": "5d4c3b2a-1f0e-4d3c-8b7a-6e5f4d3c2b1a",
  "waveform_id": "9b8a7c6d-5e4f-3a2b-1c0d-9e8f7a6b5c4d",
  "waveform_captured_at": "2026-12-31T02:01:15.000Z",
  "event_class": "OVERLOAD_TRIP",
  "severity": "CRITICAL",
  "confidence": 0.94,
  "provenance": "live",
  "model_name": "HYBRID",
  "detected_at": "2026-12-31T02:01:16.120Z"
}
```

#### D. LOTO State (`voltx/loto/{breaker_id}/state`, Retained)
```json
{
  "breaker_id": "6f1b8c2a-3b4d-4e5f-8a9b-1c2d3e4f5a6b",
  "status": "DUAL_KEY_SAFETY_LOCKED",
  "loto_session_id": "1a2b3c4d-5e6f-7a8b-9c0d-1e2f3a4b5c6d",
  "locked_by": "3f2e1d0c-9b8a-4765-a432-10fedcba9876",
  "updated_at": "2026-12-31T02:02:00.000Z"
}
```

#### E. Active Config Snapshot (`voltx/config/active`, Retained)
```json
{
  "version": 7,
  "active_model": "HYBRID",
  "sensitivity": 0.85,
  "window_length_sec": 10,
  "severity_map": {
    "OVERLOAD_TRIP": "CRITICAL",
    "HARMONIC_DISTORTION": "HIGH",
    "VOLTAGE_SAG": "MEDIUM"
  },
  "auto_resolve_n": 3,
  "broadcast_at": "2026-12-31T02:00:05.000Z"
}
```

---

## 4. WebSocket Real-Time Streaming Contract (`wss://voltx.local`)

| WebSocket Endpoint | Backing Service | Auth & Filtering | Pushed Event Types |
| :--- | :--- | :--- | :--- |
| `wss://voltx.local/ws/operations` | Operations (`LiveUpdateHub`) | Valid JWT; role-scoped widgets | `ALERT_RAISED`, `ALERT_RESOLVED`, `LOCALIZATION_UPDATED`, `LOTO_STATE_CHANGED` |
| `wss://voltx.local/ws/control` | Control (`StateBroadcaster`) | Valid JWT | `LOTO_STATE_CHANGED`, `DUAL_KEY_CONFIRMED`, `THREE_STRIKE_LOCKOUT` |
| `wss://voltx.local/ws/telemetry/{node_id}` | Telemetry | Valid JWT; `?provenance=live\|sim` | `RMS_FRAME`, `NODE_HEALTH_CHANGED` |

### WebSocket Envelope Format
```json
{
  "type": "LOTO_STATE_CHANGED",
  "provenance": "live",
  "timestamp": "2026-12-31T02:02:00.150Z",
  "payload": {
    "breaker_id": "6f1b8c2a-3b4d-4e5f-8a9b-1c2d3e4f5a6b",
    "status": "DUAL_KEY_SAFETY_LOCKED"
  }
}
```
- **Heartbeat:** Server sends `{"type":"PING"}` every `30s`; client replies `{"type":"PONG"}` within `10s` or connection closes with code `1001`.
- **Auth Failure:** Invalid or expired JWT closes immediately with application code `4401`.

---

## 5. Inter-Service Dependency Matrix (Zero Shared DB)

| Caller | Callee | Transport | Purpose |
| :--- | :--- | :--- | :--- |
| User Service | Notification Service | REST (`POST /alerts`) | Dispatch password-reset notifications (`event_id: null`) |
| Control Service | Notification Service | REST (`POST /alerts`) | Raise critical 3-strike lockout alerts (`event_id: null`) |
| Operations Service | Control Service | REST (`GET /locked`, `POST /lock`, `POST /unlock`) | Dashboard lock overview and operator/maintenance lock actions |
| Operations Service | Localization Service | REST (`GET /suspects`, `GET /faults/active`) | Live suspects and active fault attribution on dashboard |
| Operations Service | Notification Service | REST (`GET /alerts`, `PUT /alerts/{id}/resolve`) | Incident queue and closing alerts after root-cause logging |
| Localization Service | Topology Service | REST (`GET /graphs/{area_id}`) | DAG impedance/load weights for branch fault attribution |
| Diagnostics & Notification | Admin Service | REST (`GET /internal/active-config`) + MQTT (`voltx/config/active`) | Bootstrap and live-update active model, sensitivity, `severity_map`, and `N` |
| Telemetry & Diagnostics | Control Service | MQTT (`voltx/loto/+/state`) | Maintain local in-memory LOTO lock cache without synchronous DB joins |
