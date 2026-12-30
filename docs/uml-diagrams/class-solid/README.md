# L3 Class Diagrams (SOLID version)

The 5 L3 class diagrams redrawn with SOLID principles and design patterns. The old diagrams in `../class/` are kept unchanged.

- `source/`: draw.io files
- `Pictures/`: PNG and PDF exports

## SOLID principles

| Principle | How it is applied |
|---|---|
| **S**ingle Responsibility | Large classes are split so each class does one job. Example: `AlertPipeline` raises alerts, `AlertResolutionManager` resolves them and `AlertQueryService` reads them. |
| **O**pen / Closed | New behaviour is added by adding a class, not by editing one: a new LOTO state, a new report format or a new fault scenario. |
| **L**iskov Substitution | There is no inheritance, only interface realization. Any class behind an interface can replace another one. |
| **I**nterface Segregation | Large interfaces are split per client. Example: `IAdminStore` became `IConfigStore`, `IAuditStore` and `IMetricsStore`. |
| **D**ependency Inversion | Every class depends on interfaces, never on a concrete class. |

## Design patterns

| Pattern | Where | Why |
|---|---|---|
| **State** | Control: `ILOTOState` with `ActiveState`, `MaintenanceLockedState`, `OperatorLockedState` and `DualKeySafetyLockedState` | Each breaker state decides its own allowed transitions, so `LOTOStateMachine` has no big if/else. A new lock type is just a new class. |
| **Strategy** | Operations: `IReportFormatter` with `PdfReportFormatter` and `CsvReportFormatter` | The export format is chosen at runtime. A new format (for example XLSX) is a new class, and `ReportExporter` does not change. |
| **Strategy** | Simulation: `IScenarioGenerator` with one generator per fault scenario | Each scenario generates its own data. A new scenario is a new class, and `ScenarioInjector` does not change. |
| **Repository** | `AdminRepository`, `ControlRepository`, `AlertRepository` and `OperationsRepository` | Database access stays in one place, behind small store interfaces. The business classes never touch the database. |
| **Facade** | Operations: `ServiceDataClient` | Hides the calls to the Control, Localization and Notification services behind one class. |
| **Observer (publish / subscribe)** | Operations: `LiveUpdateHub` (`subscribe` / `push`). Control: `StateBroadcaster` | Dashboards subscribe once and receive live updates, with no polling from the browser. |

## Kept on purpose

The interfaces between services, such as `ISystemAdmin`, `IStateControl`, `INotification`, `IShiftHandover` and `ISyntheticSimulation`, keep the same names as in the L1 and L2 diagrams. Only the classes inside each service changed.

The matching sequence diagrams are in `../sequence-solid/`.
