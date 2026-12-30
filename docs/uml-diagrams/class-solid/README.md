# L3 Class Diagrams: SOLID revision

This folder holds a SOLID revision of the 5 L3 class diagrams in `../class/`. The originals are unchanged.

- `source/` holds the draw.io files.
- `Pictures/` holds the PNG and PDF exports.

**What stays the same:** the provided and required interfaces, which are the ports in the L1 and L2 diagrams. Examples are `ISystemAdmin`, `IActiveConfig`, `IStateControl`, `INotification`, `IMonitoringDashboard`, `IShiftHandover`, `ISyntheticSimulation` and `IDatabase`. Only the classes and interfaces inside each service changed.

## Changes per service

### Admin
- **ISP:** `IAdminStore` is split into `IConfigStore`, `IAuditStore` and `IMetricsStore`, one for each client. `AdminRepository` implements all three.

### Control
- **OCP (State pattern):** each LOTO state is its own class behind `ILOTOState`: `ActiveState`, `MaintenanceLockedState`, `OperatorLockedState` and `DualKeySafetyLockedState`. Each state decides which transitions it allows. A new lock type is a new class, and `LOTOStateMachine` does not change.
- **SRP:** `ControlEventPublisher` is split in two. `StateBroadcaster` (`IStateBroadcast`) pushes live state over WebSocket. `CriticalAlertPublisher` (`ICriticalAlert`) raises 3-strike alerts through `INotification`.
- `apply()` now takes a typed `LOTOAction` instead of a `String`.

### Notification
- **SRP:** `AlertPipeline` is split into three classes:
  - `AlertPipeline` (`IAlertPipeline`) raises alerts.
  - `AlertResolutionManager` (`IAlertResolution`) resolves alerts, both manually and automatically.
  - `AlertQueryService` (`IAlertQuery`) reads the queue and the delivery logs.
- **SRP / ISP:** alerts are stored through `IAlertStore` and delivery logs through `IDeliveryStore`. `AlertDispatcher` owns its `DeliveryLog`s. `AlertRepository` implements both interfaces.

### Operations
- **SRP:**
  - `ShiftHandoverService` implements `IShiftHandover` and only routes requests.
  - `ShiftReportCompiler` (`IShiftReport`) only compiles the report.
  - `RootCauseLogger` and `PurchasingSummaryBuilder` save their own records.
  - Logging a root cause also closes the alert, through `IAlertClosure` and then `INotification.resolve`, as in UC-13 and UC-16.
- **ISP:**
  - `IServiceData` is split into `IDashboardData`, `IShiftData` and `IAlertClosure`.
  - `IOpsStore` is split into `IReportStore`, `IRootCauseStore` and `ISpareStore`.
  - Root causes and spares each have a write interface (`IRootCauseLog`, `ISpareLog`) and a read interface (`IRootCauseQuery`, `ISpareSummary`).
- **OCP:** `IReportExport.export(report, format)` uses the `IReportFormatter` strategy (`PdfReportFormatter`, `CsvReportFormatter`). To add a new format, you add a new class.

### Simulation
- **SRP / ISP:** the old `ISimulationControl` is split. `ISimulationRunner` is implemented by `SimulationEngine` and runs scenarios. `IDatasetPipeline` is implemented by `DatasetPipeline` and prepares and splits datasets.
- **OCP:** there is one `IScenarioGenerator` per `FaultScenario`, 8 in total. The diagram shows 3 of them; the other 5 follow the same pattern. A new scenario is a new class.

## Every diagram

- **DIP:** every class depends on interfaces only.
- **LSP:** there is no class inheritance, only interface realization. The implementations of one interface can replace each other: the 4 LOTO states, the formatters and the scenario generators.

**Kept on purpose:** the provided interfaces between services, such as `ISyntheticSimulation` and `IShiftHandover`, are broader than the internal ones. They must match the L1 and L2 port names, as the PR checklist requires.

## Sequence diagrams to update

The sequence diagrams in `../sequence/` still use the old internal interfaces. If this revision is adopted, they need to be updated for these services:

- Admin: `IAdminStore`.
- Control: `ILOTOControl` with the states, and `IControlEvents`.
- Notification: `IAlertPipeline`, `IAlertStore` and `IAlertDispatch.history`.
- Operations: `IServiceData`, `IOpsStore`, `IRootCause`, `IPurchasing` and `IReportExport`.
- Simulation: `ISimulationControl`.
