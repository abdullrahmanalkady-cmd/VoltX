# L3 Class Diagrams: design patterns and SOLID

| Pattern | Where | Why |
|---|---|---|
| Strategy | `IValidationRule` (4 rules), `IClassificationModel` (5 models) | Real interchangeable implementations; a new rule or model is a new class. |
| Repository | All repositories, on a shared `IDatabase` port | Keeps persistence out of the business classes. |
| Adapter | JWT, e-mail, MQTT, WebSocket, SciPy, PyTorch, service clients | Isolates external libraries and services behind our interfaces. |
| Facade | `TelemetryService`, `DiagnosticsService`, `LocalizationService` | One entry point that orchestrates several components. |
| Publish-Subscribe | MQTT broker (Telemetry, Diagnostics, Localization), WebSocket publishers | Publishers and subscribers stay decoupled. |
| Dependency Injection | All services | Single-implementation ports are not labelled as Strategy. |

- **SRP:** one job per class (accounts / access / recovery, ingestion / transient, explain / benchmark).
- **OCP, LSP:** new behaviour is added through a new implementation of an existing interface.
- **ISP:** interfaces are split per client.
- **DIP:** services hold interfaces, never concrete classes.
