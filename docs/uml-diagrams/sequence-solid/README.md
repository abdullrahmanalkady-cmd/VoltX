# Sequence Diagrams: aligned with the SOLID class diagrams

This folder holds 6 sequence diagrams that match the class diagrams in `../class-solid/`. The old diagrams in `../sequence/` are unchanged.

- `source/` holds the draw.io files.
- `Pictures/` holds the PNG and PDF exports.

## Drawing rules

1. **Lifelines are classes and services, not interfaces.** Each lifeline is one of these:
   - a controller;
   - a component class from the L3 class diagram;
   - a model, when it is created;
   - another VoltX service («service»);
   - an external system («external»), such as the Alert Service or the MQTT Broker.
2. **There is no database.** Repositories and the shared database are not shown.
3. **Actors have no activation bar.** The actor's arrows start and end directly on its lifeline.
4. **Every message is a method from the SOLID L3 class diagrams.** Calls are numbered, and returns are dashed.

## Diagrams

| File | Use case | Scenario |
|---|---|---|
| SD-UC15-system-administration | UC-15 | Update the runtime configuration (Admin) |
| SD-UC12-state-control | UC-12 | Dual-key unlock, using the State pattern (Control) |
| SD-UC13-notifications | UC-13 | Raise a suspected-fault alert (Notification) |
| SD-UC16-shift-handover | UC-16 | Compile and export the shift report, using the formatter strategy (Operations) |
| SD-UC05-synthetic-stream-generation | UC-05 | Start a seeded scenario, using the generator strategy (Simulation) |
| SD-UC14-monitoring-dashboard | UC-14 | Open the role-based dashboard (Operations) |
