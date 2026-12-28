# **Smart Area Metering System — Use Case Definitions, Interaction Scenarios**

Industrial Telemetry Specification, Machine Diagnostic Operations

# **Part 1: Use Case Definitions (UC-01 to UC-16)**

## **1.1 Use Case 1: Manage Authentication (User Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-01: Manage Authentication |
| Subsystem | User Service |
| Type | Primary, essential |
| FRs Covered | 1.1 (Account Registration), 1.2 (User Login), 1.3 (User Logout), 1.4 (Password Profile Control) |
| Actors | User (initiator — Maintenance Engineer, Plant Operator, Project Evaluator, System Administrator), User Service |
| Description | An industrial user registers an account, signs into the Smart Area Metering System using email and password, manages credentials, and ends the session securely. The User Service hashes passwords with bcrypt, issues role-scoped JWT tokens, enforces server-side RBAC on every endpoint, and revokes tokens upon logout. |
| Preconditions | 1\. The User Service and authentication database are online on the local factory LAN. 2\. For login, logout, or profile updates, the User has an existing registered account. |
| Postconditions | Success: Account is persisted with a bcrypt hash, an authorized JWT session is active with role claims, or the session token is blocklisted upon logout. Failure: Registration, login, or unauthorized role requests are rejected with HTTP 409, 401, or 403 without modifying protected state. |
| Main Flow | 1\. The User navigates to the registration or login screen and submits email, password, and (for registration) name and assigned factory role. 2\. The User Service validates input fields, hashes the password via bcrypt (on registration), or verifies credentials against stored hashes (on login). 3\. The User Service issues a signed JWT containing user identity and role claims and routes the User to their role-specific workspace. 4\. On every subsequent API request, the User Service validates the JWT signature and role claims server-side. 5\. When finished, the User clicks Sign Out; the User Service adds the active JWT to the server-side blocklist and redirects to the login screen. |
| Alternative Flows | A1 — Password Reset (1.4): The User requests a password reset using their registered email; the User Service issues a reset token and updates the bcrypt hash upon verification. A2 — Profile Update (1.4): While authenticated, the User updates profile information or credentials; the User Service validates and persists changes. |
| Exception Flows | E1 — Duplicate Email (1.1): If the registration email already exists, the User Service rejects creation with HTTP 409 Conflict. E2 — Invalid Credentials or Revoked Token (1.2, 1.3): If credentials fail or a blocklisted JWT is presented, the User Service returns HTTP 401 Unauthorized. E3 — Unauthorized Role Access (1.4): If a valid JWT lacks the required role for an endpoint, the User Service denies access with HTTP 403 Forbidden. |

## **1.2 Use Case 2: Manage Circuit Topology Graph (Topology Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-02: Manage Circuit Topology Graph |
| Subsystem | Topology Service |
| Type | Primary, essential |
| FRs Covered | 2.1 (Topology Graph Modeling), 2.2 (Node Electrical Parameters), 2.3 (Reference Plant Template) |
| Actors | Plant Operator / System Administrator (initiator), Topology Service |
| Description | The Plant Operator or System Administrator builds, edits, and inspects the factory electrical single-line hierarchy as a Directed Acyclic Graph (DAG) linking main feeders to branch breakers and machines, assigns electrical ratings, or instantiates the field-validated North Coast brick plant reference template. |
| Preconditions | 1\. The initiator is authenticated with an active Operator or Admin JWT session. 2\. The Topology Service database is online. |
| Postconditions | Success: The validated DAG topology and node electrical ratings are persisted with zero orphan or multi-parent nodes and exposed to Localization Service. Failure: Invalid cyclic, orphan, or multi-parent edits are rejected without corrupting the stored topology. |
| Main Flow | 1\. The Plant Operator opens the Circuit Topology editor and selects Create/Edit Topology. 2\. The Operator defines the hierarchy (Main Diesel Generator/Transformer \-\> Busbars \-\> Sub-Feeders \-\> Branch Breakers \-\> Industrial Machines). 3\. The Operator assigns rated power (kVA/kW), nominal current (A), phase connection, and impedance weight to each node and clicks Save. 4\. The Topology Service validates DAG acyclicity, single-parent breaker rules, positive numeric parameters, and zero orphan nodes. 5\. The Topology Service persists the graph, overlays live operational status per node, and exposes the updated graph via IGridTopology. |
| Alternative Flows | A1 — Load Reference Plant Template (2.3): The Operator selects Load Reference Brick Plant Template; the Topology Service instantiates Main Diesel Generator \-\> Main Distribution Board \-\> Raw Material Conveyor, 4x Synchronized Vibration Motors, Green-Product Elevator VFD, and Maintenance Outlet. A2 — Move Machine Branch (2.1): The Operator reassigns a machine to a different branch breaker; the service re-validates hierarchy integrity and updates parent links. |
| Exception Flows | E1 — Orphan or Multi-Parent Violation (2.1): If a machine lacks a parent breaker or attaches to two breakers, the Topology Service rejects the save and highlights the offending node. E2 — Invalid Electrical Parameter (2.2): If rated power or nominal current is zero or negative, the service rejects the update and displays valid numeric rules. |

## **1.3 Use Case 3: Manage Feeder Capacity (Topology Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-03: Manage Feeder Capacity |
| Subsystem | Topology Service |
| Type | Primary, essential |
| FRs Covered | 3.1 (Capacity Visibility), 3.2 (Load Registration), 3.3 (Capacity Queue Promotion) |
| Actors | Plant Operator (initiator), Topology Service |
| Description | The Plant Operator monitors electrical capacity utilization across factory feeder zones, registers new machines within safe kVA limits, splits overloaded feeders into sub-feeders, and manages FIFO queuing when feeders reach maximum capacity. |
| Preconditions | 1\. The Plant Operator is authenticated with an active Operator JWT session. 2\. At least one feeder zone with a configured maximum kVA capacity exists in the Circuit Topology Graph. |
| Postconditions | Success: Machine load is registered with updated feeder counters, a 90% warning is emitted if crossed, or an over-capacity request is queued and later promoted in FIFO order. Failure: Capacity caps are strictly enforced without exceeding rated feeder limits. |
| Main Flow | 1\. The Plant Operator opens Feeder Capacity Management to review max capacity, current load count, remaining kVA, and utilization percentage per feeder. 2\. The Operator submits a new machine registration for a target feeder. 3\. The Topology Service verifies that requested load fits within remaining feeder capacity. 4\. The Topology Service registers the machine, atomically increments the feeder load counter, and recalculates utilization percentage. 5\. If utilization exceeds 90%, the Topology Service raises a high-capacity warning and logs the breach timestamp. |
| Alternative Flows | A1 — Queue Blocked Registration (3.3): If the feeder is at 100% capacity, the Topology Service places the registration into a FIFO queue and displays the exact kVA deficit. A2 — Update Limit or Split Feeder (3.2, 3.3): The Operator raises the feeder limit or splits a heavily loaded feeder into two sub-feeders; the Topology Service reallocates child breakers and automatically promotes queued registrations in FIFO order. |
| Exception Flows | E1 — Unauthorized Modification (3.2): If a Maintenance Engineer attempts to alter feeder capacity limits, the service rejects the call with HTTP 403 Forbidden. E2 — Invalid Split Allocation (3.2): If a feeder split leaves child breakers unassigned, the Topology Service rolls back the transaction. |

## **1.4 Use Case 4: Manage Monitoring (Telemetry Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-04: Manage Monitoring |
| Subsystem | Telemetry Service |
| Type | Primary, essential |
| FRs Covered | 4.1 (Single-Point MQTT Ingestion), 4.2 (Phase Sag Monitoring), 4.3 (Offline Edge Buffering) |
| Actors | Maintenance Engineer / Plant Operator (initiator), Edge Node (system actor), Telemetry Service |
| Description | The Edge Node (Microcontroller, PZEM-004T, CT Sensors) streams single-point aggregate electrical telemetry and raw current windows over MQTT to the Telemetry Service, which builds fixed-length reading windows, tracks 3-phase voltages and contactor sags, dead-letters malformed payloads, and recovers offline edge buffers cleanly. |
| Preconditions | 1\. Eclipse Mosquitto MQTT broker and Telemetry Service are running on the local factory LAN. 2\. The Single-Point Edge Node is wired safely to the main feeder test bench. |
| Postconditions | Success: Continuous time-ordered reading windows, 3-phase sag metrics, and node health states are ingested with zero data gaps after LAN drops. Failure: Malformed payloads are isolated in a dead-letter log without crashing the service. |
| Main Flow | 1\. The Maintenance Engineer connects the Single-Point Edge Node to the local MQTT broker via IEdgeNode. 2\. The Edge Node publishes JSON telemetry (Voltage, Current, Active/Apparent Power, Power Factor, Frequency, per-phase voltages, raw ADC current samples). 3\. The Telemetry Service validates the payload schema and groups consecutive readings into fixed-length analysis windows. 4\. The Telemetry Service computes 3-phase voltage balance, detects 5V–10V contactor startup sags, and updates node connection health (Online). 5\. The Telemetry Service exposes live aggregate telemetry and window streams to downstream services via ITelemetryMonitoring. |
| Alternative Flows | A1 — Local LAN Disconnection Buffering (4.3): If the local network drops (up to 30 minutes), the Telemetry Service marks node health as Delayed/Offline while the Edge Node buffers reading frames in local flash memory; upon reconnect, the Edge Node flushes buffered frames in chronological order with zero gaps. |
| Exception Flows | E1 — Malformed MQTT Payload (4.3): If a corrupted or schema-invalid JSON payload arrives, the Telemetry Service routes it to the dead-letter queue, logs the communication error separately from physical faults, and continues processing without crashing. |

## **1.5 Use Case 5: Manage Synthetic Stream Generation (Simulation Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-05: Manage Synthetic Stream Generation |
| Subsystem | Simulation Service |
| Type | Primary, essential |
| FRs Covered | 5.1 (Dataset Replay), 5.2 (Seeded Fault Injection), 5.3 (Profile Dataset Splitting) |
| Actors | Project Evaluator / System Administrator (initiator), Simulation Service, Public Dataset, MQTT Broker |
| Description | The Evaluator or Administrator cleans and resamples public industrial datasets, splits them by machine profile without data leakage, and replays reproducible seeded fault streams over MQTT using the exact physical edge schema at adjustable speeds. |
| Preconditions | 1\. The Evaluator or Admin is authenticated with an authorized JWT session. 2\. Public industrial motor/load datasets and the MQTT broker are accessible. |
| Postconditions | Success: Uniform zero-gap synthetic streams with labeled ground-truth fault classes are published to MQTT and leakage-free train/validation/test splits are saved. Failure: Random-row splitting or invalid seed configurations are rejected. |
| Main Flow | 1\. The Evaluator opens the Simulation control panel and selects a public industrial dataset and fixed random seed. 2\. The Simulation Service cleans missing entries and resamples readings to a uniform zero-gap sampling interval. 3\. The Evaluator selects replay speed (1x to 10x) and triggers scripted fault scenarios (Normal Inrush, Feeder Overload, Stator Winding Fault, Broken Rotor Bar, Bearing Fault, Stuck Sensor). 4\. The Simulation Service injects deterministic fault signatures with controlled noise and class overlap, preserving ground-truth labels. 5\. The Simulation Service publishes each reading frame to the MQTT broker using the exact physical Microcontroller JSON schema. |
| Alternative Flows | A1 — Generate ML Dataset Splits (5.3): The Evaluator triggers dataset partitioning; the Simulation Service splits train, validation, and test sets strictly by independent machine/feeder profiles with zero entity overlap and attaches provenance metadata. |
| Exception Flows | E1 — Invalid Speed Multiplier or Missing Dataset (5.1): If the dataset file is missing or speed exceeds allowed limits (1x–10x), the service aborts replay and displays a descriptive error. E2 — Data Leakage Attempt (5.3): If a configuration attempts random temporal row splitting, the Simulation Service blocks execution to preserve evaluation integrity. |

## **1.6 Use Case 6: Manage Transient (Telemetry Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-06: Manage Transient |
| Subsystem | Telemetry Service |
| Type | Primary, essential (6.3 Extended) |
| FRs Covered | 6.1 (Harmonic Spectrum Analysis), 6.2 (VFD Ramp Profiling), 6.3 (Edge Pre-Processing Mode) |
| Actors | Maintenance Engineer / Plant Operator (initiator), Telemetry Service |
| Description | The Telemetry Service executes SciPy FFT, STFT, THD, transient inrush envelope extraction, and VFD ramp profiling on incoming reading windows, passing structured signature vectors to AI diagnostic models and optionally filtering steady-state windows at the edge. |
| Preconditions | 1\. Valid fixed-length current and voltage reading windows are arriving from live edge ingestion (UC-04) or synthetic replay (UC-05). 2\. SciPy signal processing workers are running. |
| Postconditions | Success: Frequency-domain harmonics (1st–15th), THD, inrush metrics, startup voltage sags, and VFD ramp ratios are computed and forwarded to Diagnostics Service. Failure: Insufficient window sample length is logged and skipped without halting the stream. |
| Main Flow | 1\. The Telemetry Service receives a completed reading window. 2\. The service runs scipy.fft and scipy.signal.stft to compute fundamental 50 Hz amplitude, odd harmonics (3rd–15th), and Total Harmonic Distortion (THD) within 50 ms. 3\. The service extracts transient switching metrics (inrush peak current, rise time, crest factor, reactive surge) and 5V–10V startup voltage sag magnitude. 4\. The service computes VFD acceleration/deceleration ramp symmetry ratios (distinguishing 0.9–1.0 smooth elevator ramps from 20.0 direct-on-line motor starts). 5\. The Telemetry Service forwards the combined time-domain and frequency-domain feature vector to Diagnostics Service and exposes plots to the Maintenance Engineer. |
| Alternative Flows | A1 — Edge Pre-Processing Mode (6.3 — Extended): When enabled, the edge-simulated module computes RMS and harmonic summaries locally, suppresses raw waveforms during verified steady-state windows, forwards full waveforms only on transients, and reports \>70% message-volume reduction. |
| Exception Flows | E1 — Incomplete Sample Window (6.1): If a window contains fewer samples than required for FFT resolution, the service flags a data-quality warning and skips spectral extraction for that frame. E2 — Abnormal VFD Ramp Gradient (6.2): If ramp symmetry deviates sharply during elevator travel, the service tags an abnormal ramp event for downstream fault classification within 5 seconds. |

## **1.7 Use Case 7: Manage Event Behavior (Diagnostics Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-07: Manage Event Behavior |
| Subsystem | Diagnostics Service |
| Type | Primary, essential |
| FRs Covered | 7.1 (Macro Event Classification), 7.2 (Generator Idle Alerting), 7.3 (Single-Phasing Detection) |
| Actors | Maintenance Engineer / Plant Operator (initiator), Diagnostics Service |
| Description | The Diagnostics Service executes Tier-1 unsupervised baselines and a Tier-2 Random Forest classifier to separate harmless motor startups from macro electrical faults, detects single-phasing immediately, and monitors cumulative diesel generator idle runtime per 12-hour shift. |
| Preconditions | 1\. SciPy feature vectors and 3-phase voltage telemetry are arriving from Telemetry Service. 2\. Trained Isolation Forest and Random Forest models are loaded in Diagnostics Service. |
| Postconditions | Success: Every reading window is classified into a macro Event Behavior class within 100 ms; single-phasing and \>30-min generator idle warnings are published to Notification Service. Failure: Model unavailability triggers fallback to Tier-1 Statistical Thresholds with an admin warning. |
| Main Flow | 1\. The Diagnostics Service consumes an incoming SciPy feature vector. 2\. Tier-1 detectors (Statistical Thresholds and Isolation Forest) compute baseline anomaly scores. 3\. Tier-2 Random Forest classifies the window into Normal Operation, Normal Motor Startup/Inrush, Feeder Overload Spike, Unexpected Load Drop, or Stuck/Flat-lined Sensor. 4\. If classified as Normal Motor Startup/Inrush, the service suppresses overload alarms to prevent false positives. 5\. For abnormal events, the Diagnostics Service publishes the classified event payload to the broker and Notification Service within 100 ms. |
| Alternative Flows | A1 — Diesel Generator Idle Tracking (7.2): When main generator voltage is active while aggregate current stays below the production threshold, the service increments the 12-hour shift idle timer; if cumulative idle time exceeds 30 minutes, it emits a fuel-waste/engine-wear warning. A2 — Single-Phasing Detection (7.3): If one supply phase drops or exhibits severe 3-phase unbalance, the service classifies it distinctly as Single-Phasing (separate from mechanical overload) and emits an immediate alert within 2 seconds. |
| Exception Flows | E1 — Locked Breaker Telemetry (7.1): If incoming zero-current telemetry carries a "locked" tag from Control Service, the Diagnostics Service bypasses Stuck Sensor and Load Drop classification. E2 — Tier-2 Model Load Failure (7.1): If Random Forest artifacts fail to load, the service degrades safely to Tier-1 Statistical Thresholds and logs a system health error. |

## **1.8 Use Case 8: Manage Deep Learning Mechanical (Diagnostics Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-08: Manage Deep Learning Mechanical |
| Subsystem | Diagnostics Service |
| Type | Primary, essential (8.2 Extended) |
| FRs Covered | 8.1 (Waveform Fault Diagnosis), 8.2 (Thermal Degradation Tracking), 8.3 (Multi-Motor Sync Monitoring) |
| Actors | Maintenance Engineer (initiator), Diagnostics Service |
| Description | The Diagnostics Service executes PyTorch 1D-CNN inference on raw current residuals and harmonic spectra to catch early mechanical and winding faults, runs LSTM/GRU models for cumulative thermal/insulation degradation advisories, and monitors synchronization across multi-motor groups. |
| Preconditions | 1\. High-rate current residual windows and harmonic spectra are available from Telemetry Service. 2\. Trained PyTorch 1D-CNN (and Extended LSTM/GRU) weights are loaded in Diagnostics Service. |
| Postconditions | Success: Suspected mechanical/winding fault classes with calibrated confidence scores, cumulative thermal stress advisories, or multi-motor sync drift alerts are generated within 150 ms. Failure: Low-confidence ambiguous windows are tagged for review without emitting false critical alarms. |
| Main Flow | 1\. The Diagnostics Service passes incoming 1D current residual windows and spectral vectors into the PyTorch 1D-CNN model. 2\. The 1D-CNN isolates Motor Current Signature Analysis (MCSA) sidebands to classify Normal, Stator Inter-Turn Short, Broken Rotor Bar, or Bearing Degradation within 150 ms. 3\. The service attaches the predicted fault class and calibrated softmax probability confidence score to the event. 4\. The Diagnostics Service publishes the suspected fault event to Localization Service (IFaultDiagnostics) and Notification Service. 5\. The Maintenance Engineer inspects early fault alerts and confidence scores on the diagnostic workspace. |
| Alternative Flows | A1 — Thermal Degradation Tracking (8.2 — Extended): The PyTorch LSTM/GRU evaluates consecutive duty-cycle sequences to compute reconstruction error and cumulative thermal/insulation stress (factoring dust exposure, 6–10 month bearing lifecycles, and 30% 10-second overload bursts), issuing an early "Swap with Spare Motor / Schedule Rewinding" recommendation prior to burnout. A2 — Multi-Motor Sync Monitoring (8.3): The service compares RMS current and phase balance across the 4x synchronized vibration motors; if divergence exceeds 12%, it raises a Multi-Motor Sync Drift alert within 3 seconds identifying the suspected lagging axis. |
| Exception Flows | E1 — Inference Timeout or Compute Overload (8.1): If PyTorch inference exceeds the latency budget, the service logs a latency warning and falls back to Tier-2 Random Forest alerts. E2 — Low Confidence Score (8.1): If softmax confidence falls below the Admin-configured minimum threshold, the event is logged as Info rather than Critical. |

## **1.9 Use Case 9: Manage Virtual Sensing (Localization Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-09: Manage Virtual Sensing |
| Subsystem | Localization Service |
| Type | Primary, essential |
| FRs Covered | 9.1 (Soft-Sensor Disaggregation), 9.2 (Top-Three Suspect Ranking), 9.3 (Estimate Labeling Telemetry) |
| Actors | Maintenance Engineer / Plant Operator (initiator), Localization Service |
| Description | The Localization Service applies deep Virtual Sensors (Soft Sensors) to disaggregate the single-point feeder stream into individual downstream machine operating states, estimated power draw, and health scores, ranking the top three suspect machines during anomalies with explicit approximate-estimate labeling. |
| Preconditions | 1\. Active single-point telemetry and Circuit Topology Graph machine profiles are available via IGridTopology. 2\. Trained PyTorch Virtual Sensor disaggregation models are loaded. |
| Postconditions | Success: Machine-level states, power estimates (balanced within \+/-8% of feeder total), top-3 suspect rankings, and latency logs are emitted tagged explicitly as Approximate Soft-Sensor Estimates. Failure: Disaggregation outputs are never stored as certified physical sub-meter measurements. |
| Main Flow | 1\. The Localization Service ingests the aggregate feeder reading window and current machine metadata from Topology Service. 2\. The PyTorch Virtual Sensor disaggregates feeder current into per-machine operating states (Running, Idle, Off), estimated power draw (kW), and health scores. 3\. The service checks energy conservation so the sum of estimated machine loads stays within \+/-8% of total feeder load. 4\. Upon receiving a flagged anomaly from Diagnostics Service, the Localization Service ranks the top three most likely downstream machines by descending confidence score. 5\. The service tags all outputs as "Approximate Soft-Sensor Estimate", logs inference latency in milliseconds, and publishes results within 500 ms. |
| Alternative Flows | A1 — Parallel Identical Motor Overlap (9.2): When two identical motors on the same busbar start simultaneously, the Virtual Sensor assigns split confidence scores across both candidates in the top-3 suspect list rather than claiming a single certainty. |
| Exception Flows | E1 — Energy Balance Deviation (9.1): If disaggregated loads deviate beyond \+/-8% of measured feeder power, the service normalizes estimates and logs a calibration warning. E2 — Missing Machine Signature Profile (9.1): If a newly registered machine lacks a baseline signature, the service marks its soft-sensor card as "Calibrating" instead of emitting ungrounded power estimates. |

## **1.10 Use Case 10: Manage Fault Localization (Localization Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-10: Manage Fault Localization |
| Subsystem | Localization Service |
| Type | Primary, essential |
| FRs Covered | 10.1 (Graph Fault Correlation), 10.2 (Branch Fault Inspection), 10.3 (Live Localization Broadcast) |
| Actors | Maintenance Engineer / Plant Operator (initiator), Localization Service |
| Description | The Localization Service correlates Virtual Sensor rankings, harmonic signatures, and breaker states against the NetworkX Circuit Topology Graph to identify the exact suspected machine, upstream breaker, and feeder path, broadcasting live red path highlights to dashboards. |
| Preconditions | 1\. A validated Circuit Topology Graph is loaded from Topology Service. 2\. An anomaly event from Diagnostics Service and top-3 machine rankings from Virtual Sensing are received. |
| Postconditions | Success: The anomaly is tagged with localized node ID, upstream breaker ID, branch path, and feeder load share, and highlighted in red on all connected topology views within 500 ms. Failure: Unmapped anomalies fall back to main-feeder level alerting with a topology-check warning. |
| Main Flow | 1\. The Localization Service receives a fault event (IFaultDiagnostics) alongside top-3 Virtual Sensor suspect scores. 2\. The service traverses the Topology DAG (IGridTopology), correlating suspect scores, branch impedance weights, and active breaker states (excluding locked/de-energized branches) within 100 ms. 3\. The service tags the anomaly record with suspected machine node ID, upstream breaker ID, branch path from Main Distribution Board, feeder zone, and branch load share percentage. 4\. The Localization Service broadcasts the localized fault payload over WebSockets (IVirtualLocalization) within 500 ms. 5\. The Maintenance Engineer or Plant Operator clicks the red highlighted branch to inspect upstream breaker ratings, load share, and navigate directly to LOTO breaker controls. |
| Alternative Flows | A1 — Incident Cleared Restoration (10.3): When Notification Service marks the incident resolved (manually or automatically), the Localization Service broadcasts a status clear event that restores the branch path color to normal green. |
| Exception Flows | E1 — De-Energized Suspect Branch (10.1): If the top-ranked machine sits behind a Locked breaker, the correlation engine automatically shifts localization to the next active suspect branch. E2 — WebSocket Disconnect (10.3): If a dashboard WebSocket drops, the client falls back to REST polling to fetch current localized fault highlights upon reconnect. |

## **1.11 Use Case 11: Manage Explainability (Diagnostics Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-11: Manage Explainability |
| Subsystem | Diagnostics Service |
| Type | Primary, essential |
| FRs Covered | 11.1 (Feature Attribution Explanation), 11.2 (Multi-Model Benchmarking), 11.3 (Data Provenance Labeling) |
| Actors | Maintenance Engineer / Project Evaluator (initiator), Diagnostics Service |
| Description | The Diagnostics Service computes SHAP or gradient saliency attributions to attach non-empty plain-language explanations to every alert, and runs unified multi-model benchmarks (Precision, Recall, F1, Confusion Matrices) with mandatory Live/Public/Synthetic data provenance tags. |
| Preconditions | 1\. An anomaly event has been flagged by Diagnostics Service, OR an Evaluator triggers model evaluation on a held-out profile split. 2\. SHAP/saliency explainers and benchmark test splits are available. |
| Postconditions | Success: Every published alert carries a non-empty plain-language explanation and feature attribution chart; all 5 model tiers are evaluated on the identical split with explicit provenance badges. Failure: Unlabeled mixed-source metric aggregation or empty explanation payloads are blocked. |
| Main Flow | 1\. Whenever Diagnostics Service flags an anomaly, the Explainability module computes SHAP values (for Random Forest) or gradient saliency scores (for 1D-CNN/LSTM). 2\. The module formats top contributing features (e.g., 5th Harmonic Spike, THD increase, Inrush Ratio) into a plain-language sentence and feature importance bar payload. 3\. The service verifies that the explanation field is non-empty and attaches it to the alert event. 4\. The Maintenance Engineer expands the alert card to read the explanation and inspect feature bars. 5\. In evaluation mode, the Project Evaluator requests a benchmark report (IExplainability); the service evaluates Statistical Thresholds, Isolation Forest, Random Forest, 1D-CNN, and LSTM/GRU on the identical held-out split and displays per-class Precision, Recall, F1, macro-F1, and Confusion Matrices tagged by data source. |
| Alternative Flows | A1 — Export Provenance Bundle (11.3): The Evaluator exports benchmark metrics as JSON or CSV; every exported row retains its explicit Live Hardware, Public Dataset, or Synthetic Injection provenance tag. |
| Exception Flows | E1 — Empty Explanation Guard (11.1): If SHAP fails on a corrupted feature vector, the service generates a fallback harmonic/RMS rule summary so 0% of alerts ship with an empty explanation. E2 — Mixed Provenance Rejection (11.3): If an evaluation request tries to combine Live Hardware and Synthetic rows into one unlabeled score, the service rejects the merge and enforces separate provenance-tagged tables. |

## **1.12 Use Case 12: Manage State Control (Control Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-12: Manage State Control |
| Subsystem | Control Service |
| Type | Primary, essential |
| FRs Covered | 12.1 (Breaker LOTO State Machine), 12.2 (Role Breaker Locking), 12.3 (Dual-Key Safety Lockout), 12.4 (Three-Strike Overload Lockout) |
| Actors | Maintenance Engineer / Plant Operator (initiator), Control Service |
| Description | The Control Service governs simulated breaker Lockout/Tagout (LOTO) states with server-side JWT authorization, enforces Dual-Key Safety Lockout for physical repairs, tags telemetry on locked branches to prevent false alarms, and automatically locks branches to Maintenance after 3 consecutive overload trips. |
| Preconditions | 1\. The initiator holds an active Engineer or Operator JWT token. 2\. Target breaker nodes exist in the Circuit Topology Graph and are tracked by Control Service. |
| Postconditions | Success: Breaker transitions cleanly among Active, Locked by Maintenance, Locked by Plant Operator, or Dual-Key Safety Locked with an immutable audit entry, live WebSocket broadcast, and locked-telemetry tagging. Failure: Unauthorized role transitions, single-key re-energization, or post-3-strike operator resets are blocked. |
| Main Flow | 1\. The Maintenance Engineer or Plant Operator selects a breaker and requests a Lock or Unlock state transition via IStateControl. 2\. The Control Service validates the caller's JWT role server-side (Engineer: assigned machines when not Operator-locked; Operator: any feeder/breaker). 3\. The Control Service transitions the breaker state, writes an immutable audit log (user ID, timestamp, from-state, to-state, reason), and tags telemetry from locked branches as "locked". 4\. The Control Service broadcasts the updated breaker state live via WebSockets to all connected frontends. |
| Alternative Flows | A1 — Dual-Key Safety Lockout (12.3): When a breaker is placed in Dual-Key Safety Locked status for physical repair, re-energization requires separate authenticated confirmation keys from both Plant Operator and Maintenance/Safety before transitioning to Active. A2 — Three-Strike Overload Auto-Lockout (12.4): The Control Service counts consecutive Feeder Overload Spike trips on the same localized branch; on the 3rd consecutive trip without an intervening maintenance inspection log, it automatically transitions the breaker to Locked by Maintenance and emits a Critical Alert via INotification. |
| Exception Flows | E1 — Unauthorized Role or Operator Lock Override (12.1, 12.2): If an Engineer attempts to unlock an Operator-locked breaker or an unassigned feeder, the Control Service returns HTTP 403 Forbidden. E2 — Incomplete Dual-Key or Uninspected 3-Strike Reset (12.3, 12.4): If only one key is submitted under Dual-Key Lockout, or an Operator attempts to reset a 3-strike locked breaker before a Maintenance inspection log is recorded, the service blocks energization and states the safety hold reason. |

## **1.13 Use Case 13: Manage Notifications (Notification Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-13: Manage Notifications |
| Subsystem | Notification Service |
| Type | Primary, essential |
| FRs Covered | 13.1 (Priority Alert Pipeline), 13.2 (Incident Queue Resolution), 13.3 (Multi-Channel Delivery Logging) |
| Actors | Maintenance Engineer / Plant Operator (initiator), Notification Service, External Alert Service |
| Description | The Notification Service maps incoming anomalies and lockouts into severity-ranked alerts strictly worded as "suspected" or "possible", pushes live incidents to filterable queues, supports manual and automatic resolution (after N \= 3 normal windows), and logs mock push/email/webhook deliveries. |
| Preconditions | 1\. An anomaly, localization, or 3-strike lockout event arrives on INotification. 2\. Admin priority mappings and auto-resolution count (default N \= 3\) are configured. |
| Postconditions | Success: Prioritized alert is stored, streamed over WebSockets within 1 second, dispatched to mock channels with audit logs, and resolved cleanly upon recovery or manual clearance. Failure: Any template attempting "confirmed" phrasing is rejected or sanitized to "suspected/possible". |
| Main Flow | 1\. The Notification Service receives an anomaly event with suspected machine, localized branch, fault class, confidence, and SHAP explanation. 2\. The service assigns severity (Critical, Warning, Info) and renders the alert text strictly using "suspected" or "possible" wording. 3\. The service adds the alert to the prioritized incident queue and pushes it over WebSockets to dashboards within 1 second. 4\. Background tasks dispatch notifications across mock Push, Email, and Webhook adapters (IAlertService) and log delivery timestamps, recipients, and statuses. 5\. The Plant Operator or Maintenance Engineer filters the queue by severity/branch/status and resolves investigated alerts manually. |
| Alternative Flows | A1 — Automatic Recovery Resolution (13.2): If the localized branch produces N consecutive normal reading windows (default N \= 3\) without manual intervention, the Notification Service automatically transitions the active alert to Resolved and logs the system resolution timestamp. |
| Exception Flows | E1 — Mock Webhook Failure Retry (13.3): If a mock webhook dispatch fails, the background task queues and retries delivery up to 3 attempts before marking the channel log as Failed. E2 — Prohibited Wording Guard (13.1): If an upstream message payload contains definitive phrasing ("confirmed"), the Notification Service blocks or rewrites it to "suspected" to guarantee 0% confirmed labels. |

## **1.14 Use Case 14: Manage Centralized AI Monitoring Dashboard (Operations Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-14: Manage Centralized AI Monitoring Dashboard |
| Subsystem | Operations Service |
| Type | Primary, essential |
| FRs Covered | 14.1 (Engineer Diagnostic View), 14.2 (Operator Operational View), 14.3 (Role Guarding Live Refresh) |
| Actors | Maintenance Engineer / Plant Operator (initiator), Operations Service |
| Description | The Operations Service delivers role-guarded real-time React workspaces tailored to Maintenance Engineers (waveforms, harmonics, Virtual Sensor cards, SHAP alerts, LOTO) and Plant Operators (feeder capacity gauges, interactive Circuit Topology Graph, incident queue), updating within 5 seconds of MQTT arrival. |
| Preconditions | 1\. The user is authenticated with a valid Engineer or Operator JWT session. 2\. Backend REST APIs and WebSocket channels (IStateControl, IVirtualLocalization, INotification) are active. |
| Postconditions | Success: Role-appropriate workspace renders with unauthorized controls hidden, live telemetry refreshes within \<=5 seconds, and localized faults and LOTO controls are reachable in \<=2 clicks. Failure: Expired sessions redirect cleanly to login; disconnected WebSockets display a reconnect banner. |
| Main Flow | 1\. The Maintenance Engineer or Plant Operator opens the Centralized AI Monitoring Dashboard (IMonitoringDashboard). 2\. The Operations Service inspects the JWT role claim and renders only permitted workspace views and controls. 3\. The Engineer monitors live current waveforms, SciPy harmonic bar charts, Virtual Sensor health cards (labeled Approximate Soft-Sensor Estimate), SHAP alert feeds, and inline LOTO controls. 4\. The Operator monitors feeder capacity gauges, the interactive D3 Circuit Topology Graph with red fault highlights, and the prioritized incident queue. 5\. Incoming MQTT events propagate to charts, Virtual Sensor cards, topology colors, and alert badges within \<=5 seconds; clicking an active incident navigates directly to the localized topology node and LOTO widget in \<=2 interactions. |
| Alternative Flows | A1 — Alert Detail Drill-Down (14.1): Clicking any alert expands the SHAP feature importance bar chart, plain-language electrical explanation, and top-3 suspect machine probabilities. |
| Exception Flows | E1 — Unauthorized Route Access (14.3): If an Engineer navigates directly to an Admin or Operator-only URL, the UI hides the view and backend endpoints return HTTP 403\. E2 — High-Rate Stream Backpressure (14.3): During 10x replay bursts, the dashboard throttles chart repaint frames so UI controls and LOTO buttons remain responsive. |

## **1.15 Use Case 15: Manage System Administration (Admin Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-15: Manage System Administration |
| Subsystem | Admin Service |
| Type | Primary, essential |
| FRs Covered | 15.1 (Runtime Threshold Tuning), 15.2 (System Health Auditing), 15.3 (Container Stack Orchestration) |
| Actors | System Administrator (initiator), Admin Service |
| Description | The System Administrator tunes anomaly thresholds, window sizes, alert priorities, user roles, and active AI inference models at runtime without rebuilding containers, inspects system throughput, latency percentiles, and audit logs, and deploys the entire stack locally via Docker Compose. |
| Preconditions | 1\. The Administrator holds an active Admin JWT session. 2\. The containerized platform is running on the local factory LAN host. |
| Postconditions | Success: Validated configuration and active model changes apply immediately without container restarts; throughput, p50/p95/p99 latency, and audit logs are visible. Failure: Invalid parameter ranges or non-Admin calls are rejected without disrupting live inference. |
| Main Flow | 1\. The System Administrator launches the platform stack via docker compose up on the local factory LAN host (zero external internet required). 2\. The Admin opens System Administration (ISystemAdmin) and reviews live MQTT throughput (messages/sec), p50/p95/p99 AI inference latency, and chronological audit logs. 3\. The Admin updates z-score thresholds, reading window length, alert priority mappings, or switches the active AI model (Statistical, Isolation Forest, Random Forest, 1D-CNN, LSTM/GRU). 4\. The Admin Service validates parameter bounds and broadcasts the updated runtime configuration to Diagnostics Service and Notification Service. 5\. Services apply the updated settings immediately with zero container rebuilds or restarts, and the Admin Service logs the configuration change. |
| Alternative Flows | A1 — Container Health Auto-Recovery (15.3): If a backend microservice container fails unexpectedly, Docker Compose health checks automatically restart the container, and MQTT QoS 1 resumes unprocessed window delivery without message loss. |
| Exception Flows | E1 — Out-of-Range Parameter (15.1): If the Admin submits a negative z-score threshold or invalid window length, the Admin Service rejects the payload with HTTP 400 and preserves current settings. E2 — Non-Admin Access Attempt (15.2): If an Operator or Engineer calls any /admin endpoint, the service immediately returns HTTP 403 Forbidden. |

## **1.16 Use Case 16: Manage Shift Handover (Operations Service)**

| Field | Detail |
| :---- | :---- |
| Use Case ID / Name | UC-16: Manage Shift Handover |
| Subsystem | Operations Service |
| Type | Primary, essential |
| FRs Covered | 16.1 (Shift Handover Compilation), 16.2 (Physical Root-Cause Logging), 16.3 (Spare Tool Consumption) |
| Actors | Plant Operator / Maintenance Engineer / System Administrator (initiator), Operations Service |
| Description | The Operations Service automatically compiles an exportable 12-hour Shift Handover Report summarizing suspected faults, overload trip counts, diesel generator idle time, and active LOTO locks, while capturing verified engineer physical root causes (for retraining) and damaged tools/spare motor swaps (for purchasing). |
| Preconditions | 1\. Shift telemetry, incident history, generator idle timers, and LOTO logs have been recorded during the 12-hour shift. 2\. The initiator is authenticated as Engineer, Operator, or Admin. |
| Postconditions | Success: Verified physical root-cause labels are linked to AI predictions, spare/tool consumption is flagged in the Purchasing Summary, and the immutable 12-hour Shift Handover Report is archived and exportable as PDF/CSV. Failure: Alert resolution without a verified root-cause category is blocked. |
| Main Flow | 1\. When resolving an investigated anomaly alert, the Maintenance Engineer enters the verified physical root cause (e.g., dropped phase, conveyor material jam, worn bearing, dust overheating) and post-inspection notes. 2\. The Engineer optionally logs any spare motor swaps or damaged maintenance tools/equipment consumed during the repair. 3\. The Operations Service stores the physical root-cause label linked to the original AI prediction for model retraining and false-positive auditing. 4\. Every 12 hours at shift changeover, the Operations Service automatically compiles peak kVA, suspected faults, overload trip/reset counts, generator idle runtime, active LOTO locks, and a flagged Purchasing Summary into a structured Shift Handover Report (IShiftHandover). 5\. The incoming Plant Operator or Admin views the archived report and exports it as PDF or CSV. |
| Alternative Flows | A1 — On-Demand Mid-Shift Export (16.1): An Admin or Plant Operator exports an interim shift summary before the 12-hour schedule completes to review urgent purchasing requisitions for broken tools. |
| Exception Flows | E1 — Missing Root-Cause Selection (16.2): If an Engineer attempts to close an investigated fault alert without selecting a verified physical root-cause category, the Operations Service blocks closure and highlights the required field. |

# **Part 2: Interaction Scenarios (Scenarios 1 to 16\)**

## **Scenario 1: Manage Authentication (Eng. Khaled Nabil, Maintenance Engineer)**

Real Context: Employee Eng. Khaled Nabil (khaled.nabil@alameinbrick.local, Role: Maintenance Engineer) \| Shift Start: 07:00 AM \| Subsystem: User Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 07:00 AM, Eng. Khaled Nabil opens the IndusSense AI portal on the local LAN (http\://192.168.10.20) and enters email "khaled.nabil@alameinbrick.local" and password "Maint\#Alamein26". | 2\. Validates fields, checks the bcrypt hash for "khaled.nabil@alameinbrick.local", issues signed JWT "JWT-ENG-4410" (role: engineer, exp: 12h), and opens the Maintenance Engineer Diagnostic Workspace. |
| 3\. At 07:08 AM, Khaled opens Profile Settings, enters current password "Maint\#Alamein26" and new password "MotorSafe@2026", and clicks Save. | 4\. Verifies current password, hashes "MotorSafe@2026" via bcrypt, updates the user record, and displays "Credentials updated successfully." |
| 5\. At 07:00 PM (end of 12-hour shift), Khaled clicks Sign Out. | 6\. Adds "JWT-ENG-4410" to the server-side token blocklist, clears client session storage, and redirects Khaled to the login screen. |

### **Alternative Courses**

* Step 2 (Wrong Password): If Khaled enters "Maint\#2025", User Service returns HTTP 401 Unauthorized and displays "Invalid email or password."  
* Step 2 (Duplicate Registration): If Admin attempts to register "khaled.nabil@alameinbrick.local" again, User Service returns HTTP 409 Conflict.  
* Step 3 (Wrong Role Endpoint): If Khaled sends a request with "JWT-ENG-4410" to /admin/models, User Service verifies role claims server-side and returns HTTP 403 Forbidden.

## **Scenario 2: Manage Circuit Topology Graph (Sherif Tarek, Plant Operator)**

Real Context: Operator Sherif Tarek (role: operator, Session: JWT-OP-9021) \| Facility: North Coast Automated Brick Plant \| Subsystem: Topology Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 08:15 AM, Sherif Tarek opens the Circuit Topology Editor and clicks "Load Reference Brick Plant Template". | 2\. Parses the reference plant JSON, validates DAG acyclicity and zero orphan nodes, and instantiates GEN-01 (Main Diesel Generator) \-\> MDB-01 (Main Distribution Board) \-\> CB-01 (Raw Material Conveyor M-01), CB-02 (4x Vibration Motors VIB-01..04), CB-03 (Elevator VFD ELV-01), and CB-04 (Maintenance Outlet). |
| 3\. Sherif selects node M-01 (Raw Material Conveyor) and assigns Rated Power \= 15.0 kW, Nominal Current \= 28.5 A, Phase \= 3-Phase, Impedance Weight \= 0.18, then clicks Save. | 4\. Validates positive numeric parameters, saves electrical ratings to M-01, overlays live status (Active), and publishes the updated graph via IGridTopology to Localization Service. |
| 5\. At 08:25 AM, Sherif adds a new machine MIX-01 (Batch Mixer, 22 kW) under breaker CB-05 on sub-feeder F-01. | 6\. Verifies CB-05 is a valid single parent with no cycles, attaches MIX-01, and renders the updated live topology node. |

### **Alternative Courses**

* Step 6 (Multi-Parent Violation): If Sherif attempts to connect MIX-01 simultaneously to CB-01 and CB-05, Topology Service rejects the save and displays "Machine node cannot be assigned to multiple parent breakers."  
* Step 4 (Negative Rating): If Sherif enters Nominal Current \= \-5 A, Topology Service rejects the update and highlights the positive-number constraint.

## **Scenario 3: Manage Feeder Capacity (Sherif Tarek, Plant Operator)**

Real Context: Operator Sherif Tarek (role: operator) \| Sub-Feeder F-01 (Max Capacity: 100 kVA, Current Load: 82 kVA / 82%) \| Subsystem: Topology Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 09:30 AM, Sherif Tarek opens Feeder Capacity Overview for sub-feeder F-01. | 2\. Displays Max Capacity \= 100 kVA, Registered Load \= 82 kVA, Remaining \= 18 kVA, Utilization \= 82% (Normal). |
| 3\. Sherif registers COMP-02 (Air Compressor, 12 kVA) onto F-01 and clicks Confirm. | 4\. Confirms 82 \+ 12 \= 94 kVA \<= 100 kVA, atomically increments F-01 load to 94 kVA (94%), raises a 90% Capacity Warning banner, and logs the threshold breach timestamp 2026-12-28 09:31. |
| 5\. At 09:40 AM, Sherif tries to register PUMP-03 (Hydraulic Pump, 10 kVA) onto F-01. | 6\. Detects 94 \+ 10 \= 104 kVA \> 100 kVA, places PUMP-03 at position \#1 in the F-01 FIFO queue, and states "Queued: Feeder F-01 deficit of 4 kVA." |
| 7\. At 09:50 AM, Sherif updates F-01 limit to 120 kVA (after transformer upgrade) and clicks Apply. | 8\. Updates capacity to 120 kVA, automatically promotes PUMP-03 from the FIFO queue, increments load to 104 kVA (86.7%), and clears the 90% warning. |

### **Alternative Courses**

* Step 7 (Feeder Split): Instead of raising the cap, Sherif selects "Split Feeder F-01" into F-01A (60 kVA) and F-01B (60 kVA); Topology Service migrates child breakers without data loss and promotes queued PUMP-03 to F-01B.

## **Scenario 4: Manage Monitoring (Eng. Khaled Nabil, Edge Node EDGE-01)**

Real Context: Edge Node EDGE-01 (ESP32 \+ PZEM-004T \+ 100A Split-Core CT) on MDB-01 \| Local Mosquitto Broker 192.168.10.20:1883 \| Subsystem: Telemetry Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 10:00 AM, Eng. Khaled Nabil powers on EDGE-01 on the main feeder and opens Live Telemetry Monitoring. | 2\. Establishes MQTT connection on topic plant/mdb01/telemetry, displays Node Health \= Online, and begins receiving 10 samples/sec (V\_L1=221V, V\_L2=220V, V\_L3=222V, I=64.2A, P=41.8kW, PF=0.91, f=50.0Hz). |
| 3\. At 10:02 AM, M-01 (Conveyor) contactor engages, pulling an instantaneous startup surge. | 4\. Groups consecutive samples into a fixed-length reading window WIN-100201, detects a 7.5V contactor startup sag (221V \-\> 213.5V), and publishes updated sag telemetry to the dashboard within 1.4s. |
| 5\. At 10:15 AM, a factory switch reboot disconnects the local LAN Wi-Fi for 12 minutes. | 6\. Marks EDGE-01 health as Delayed / Offline while EDGE-01 buffers all reading frames locally in flash memory without dropping samples. |
| 7\. At 10:27 AM, LAN Wi-Fi restores and EDGE-01 reconnects to 192.168.10.20:1883. | 8\. Flushes all 12 minutes of buffered frames in strict timestamp order, updates health to Online, and confirms zero timestamp gaps in central storage. |

### **Alternative Courses**

* Step 2 (Malformed Payload): If EMI corrupts a JSON frame ({"voltage": "NaN", "current": null}), Telemetry Service routes the frame to dlq/telemetry, logs a data-quality error without raising a physical fault, and keeps ingesting subsequent frames with zero crashes.

## **Scenario 5: Manage Synthetic Stream Generation (Dr. Karim Fathy, Project Evaluator)**

Real Context: Evaluator Dr. Karim Fathy (role: evaluator, Session: JWT-EV-310) \| Public Dataset: CWRU\_Industrial\_Motor\_v2.csv \| Seed: 42 \| Subsystem: Simulation Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 11:00 AM, Dr. Karim Fathy opens Simulation Control, selects CWRU\_Industrial\_Motor\_v2.csv, sets Seed \= 42, and triggers Dataset Preparation. | 2\. Cleans missing timestamps, resamples to uniform 100 ms intervals (zero gaps), and partitions Train (70%), Validation (15%), and Test (15%) strictly by machine profile with zero entity overlap. |
| 3\. Karim selects Replay Speed \= 2x, triggers Scenario "Stator Winding Fault" \+ "Normal Inrush", and clicks Start Replay. | 4\. Injects deterministic fault signatures with controlled EMI noise using Seed 42, attaches ground-truth labels, and streams frames to MQTT topic plant/mdb01/telemetry using the exact EDGE-01 JSON schema. |
| 5\. Karim runs the exact same Seed 42 replay a second time to verify reproducibility. | 6\. Produces a bit-for-bit identical synthetic telemetry stream and identical dataset splits. |

### **Alternative Courses**

* Step 2 (Random Split Attempt): If a script tries to enable split\_mode="random\_row", Simulation Service rejects the request and displays "Profile-based splitting is mandatory to prevent temporal data leakage."

## **Scenario 6: Manage Transient (Eng. Khaled Nabil, Maintenance Engineer)**

Real Context: Reading Window WIN-112045 during Green-Product Elevator ELV-VFD-01 lift cycle \| Subsystem: Telemetry Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 11:20 AM, WIN-112045 arrives as the VFD-driven elevator lifts a pallet of wet bricks. | 2\. Executes scipy.fft and scipy.signal.stft in 34 ms, extracting 50 Hz fundamental (42.1 A), odd harmonics 3rd–15th, Total Harmonic Distortion THD \= 14.8%, crest factor 1.62, and 6.2V startup sag. |
| 3\. Eng. Khaled Nabil opens the Transient Harmonic Spectrum panel for WIN-112045. | 4\. Renders the harmonic spectrum bar plot, STFT spectrogram, and VFD ramp card showing acceleration symmetry ratio \= 0.94 (normal smooth ramp vs 20.0 direct-on-line start). |
| 5\. Telemetry Service packages the SciPy time-domain and frequency-domain signature vector. | 6\. Forwards vector VEC-112045 to Diagnostics Service for multi-tier AI classification. |

### **Alternative Courses**

* Step 4 (Abnormal VFD Binding): If mechanical rail binding distorts ELV-VFD-01 acceleration symmetry to 0.58, Telemetry Service flags an abnormal VFD ramp transition within 3.2s before green-product scrap exits the elevator.  
* Step 1 (Edge Pre-Processing Mode — Extended): When Khaled enables Edge Pre-Processing Mode during steady-state operation, the edge container forwards summary features only (reserving full raw windows for transients) and reports 76.4% MQTT message-volume reduction.

## **Scenario 7: Manage Event Behavior (Sherif Tarek, Eng. Khaled Nabil)**

Real Context: Shift 1 (07:00 AM – 07:00 PM) \| Main Diesel Generator GEN-01, Conveyor M-01 \| Subsystem: Diagnostics Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 11:45 AM, M-01 (Conveyor) starts normally, creating a brief 3.8x current spike for 1.2s. | 2\. Runs Tier-1 Statistical Thresholds \+ Isolation Forest (flags spike) and Tier-2 Random Forest on SciPy features, classifying WIN-114502 in 42 ms as Normal Motor Startup/Inrush and suppressing false overload alarms. |
| 3\. At 12:10 PM, raw aggregate stone jams the conveyor belt, holding current at 142% rated load for 9s. | 4\. Tier-2 Random Forest classifies WIN-121011 as Feeder Overload Spike (confidence: 0.94) and publishes the anomaly event to the broker in 68 ms. |
| 5\. During afternoon maintenance (01:00 PM – 01:32 PM), GEN-01 remains running at 380V with aggregate current below production threshold (\<8 A). | 6\. Accumulates shift idle time to 32 minutes (\>30-min allowance), emits a Warning: Suspected Diesel Generator Idle Waste (\>30 min) alert to Sherif Tarek, and records 32 min for the Shift Handover Report. |

### **Alternative Courses**

* Step 3 (Single-Phasing): If contactor Phase L2 drops to 14V while L1/L3 spike to 168% current, Diagnostics Service detects Single-Phasing (distinct from mechanical overload) and emits a Critical alert to Eng. Khaled within 1.6s recommending immediate breaker inspection.

## **Scenario 8: Manage Deep Learning Mechanical (Eng. Khaled Nabil, Maintenance Engineer)**

Real Context: 4x Synchronized Vibration Motors (VIB-01 to VIB-04), Conveyor Motor M-01 \| Subsystem: Diagnostics Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 02:15 PM, high-rate current residual window WIN-141508 arrives showing micro-harmonic sidebands around 50 Hz \+/- 2sf. | 2\. Executes PyTorch 1D-CNN inference in 92 ms, diagnosing Suspected Broken Rotor Bar with calibrated softmax probability 0.89. |
| 3\. Eng. Khaled Nabil clicks the early diagnostic notification on his workspace. | 4\. Displays the Suspected Broken Rotor Bar (89% confidence) alert card and forwards the event via IFaultDiagnostics to Localization Service. |
| 5\. At 02:40 PM, vibration table motor VIB-03 experiences bearing drag, causing a 15.2% current/phase divergence from VIB-01, VIB-02, VIB-04. | 6\. Detects divergence \> 12% threshold, emits a Multi-Motor Sync Drift alert within 2.4s, and identifies VIB-03 as the suspected lagging drive axis to stop green-product scrap. |

### **Alternative Courses**

* Step 4 (Thermal Degradation Advisory — Extended): PyTorch LSTM/GRU evaluates 8 weeks of M-01 duty cycles (cement dust exposure \+ three 30% / 10s overload bursts), computes thermal stress index \= 84/100 (efficiency drifted toward 52%), and issues "Advisory: Swap M-01 with Warehouse Spare Motor / Schedule Rewinding" prior to burnout (avoiding 2–3 days of rewinding/varnish curing downtime).

## **Scenario 9: Manage Virtual Sensing (Eng. Khaled Nabil, Maintenance Engineer)**

Real Context: Single-Point Feeder MDB-01 Aggregate Load \= 68.4 kW \| 4 Downstream Machine Groups without Physical Sub-Meters \| Subsystem: Localization Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 02:15 PM, Localization Service receives aggregate feeder window WIN-141508 (68.4 kW) alongside the 1D-CNN fault flag. | 2\. Runs PyTorch Virtual Sensor disaggregation, estimating: M-01 Conveyor: Running (14.6 kW, Health 62%), VIB-01..04: Running (31.2 kW, Health 91%), ELV-VFD-01: Running (18.9 kW, Health 95%), OUT-01: Idle (0.8 kW) — sum 65.5 kW (within \-4.2%, inside \+/-8% balance bound). |
| 3\. Localization Service ranks anomaly attribution across active downstream machines. | 4\. Outputs Top-3 Suspects: \#1 M-01 Conveyor (0.81), \#2 VIB-03 (0.12), \#3 ELV-VFD-01 (0.04) and logs inference latency (58 ms). |
| 5\. Eng. Khaled Nabil views the Machine Health Cards on his dashboard. | 6\. Renders all power/state values with the explicit badge "Approximate Soft-Sensor Estimate" (never stored as certified physical meter readings) within 380 ms. |

### **Alternative Courses**

* Step 4 (Simultaneous Identical Starts): If VIB-01 and VIB-02 start at the exact same second, Virtual Sensor reports split top-2 confidence (VIB-01: 0.46, VIB-02: 0.44) rather than overclaiming certainty.

## **Scenario 10: Manage Fault Localization (Sherif Tarek, Eng. Khaled Nabil)**

Real Context: Anomaly ANOM-7741 (Suspected Broken Rotor Bar, Top Suspect \#1 M-01 Conveyor: 0.81) \| Subsystem: Localization Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 02:15 PM, Localization Service correlates ANOM-7741 and top-3 Virtual Sensor rankings with the Topology DAG (IGridTopology). | 2\. Traverses active branches in 45 ms, confirms CB-01 is Active (not locked), and tags ANOM-7741 with Node: M-01, Upstream Breaker: CB-01 (40A), Path: GEN-01 \-\> MDB-01 \-\> F-01 \-\> CB-01 \-\> M-01, Feeder Load Share: 21.3%. |
| 3\. Localization Service pushes the localized event over WebSockets (IVirtualLocalization). | 4\. Illuminates M-01 and branch path MDB-01 \-\> F-01 \-\> CB-01 \-\> M-01 in red across both Sherif's and Khaled's live Topology Graph views within 320 ms. |
| 5\. Eng. Khaled clicks the red highlighted CB-01 / M-01 node. | 6\. Opens the Branch Fault Inspection drawer showing Breaker CB-01 (40A), impedance 0.18, load share 21.3%, suspected fault class, and a direct one-click button to LOTO Breaker Control. |

### **Alternative Courses**

* Step 2 (Breaker Already Locked): If CB-01 is currently Locked by Maintenance, Localization Service excludes M-01 and localizes the anomaly onto the next highest active suspect branch (CB-02 \-\> VIB-03).

## **Scenario 11: Manage Explainability (Eng. Khaled Nabil, Dr. Karim Fathy)**

Real Context: Alert ANOM-7741 (Engineer View), Held-Out Test Split TEST-SEED42 (Evaluator View) \| Subsystem: Diagnostics Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 02:16 PM, Eng. Khaled Nabil expands Alert ANOM-7741 to verify why the AI flagged M-01. | 2\. Computes gradient saliency / SHAP attributions and displays plain-language text: "Suspected Broken Rotor Bar driven by \+310% Rotor Slip Sideband Energy (+0.44), 5th Harmonic Spike (+0.29), and THD rise to 14.8% (+0.18)" alongside a feature importance bar chart (0% empty explanations). |
| 3\. At 04:00 PM, Evaluator Dr. Karim Fathy opens the Model Benchmarking tab (IExplainability) and selects TEST-SEED42. | 4\. Evaluates Statistical Thresholds, Isolation Forest, Random Forest, PyTorch 1D-CNN, and LSTM/GRU on the identical held-out split and displays side-by-side Precision, Recall, F1, macro-F1, and Confusion Matrices. |
| 5\. Karim clicks "Export Evaluation CSV". | 6\. Exports metrics with mandatory provenance badges (Synthetic Injection — Seed 42, Public Dataset, or Live Hardware) attached to every row. |

### **Alternative Courses**

* Step 4 (Mixed Provenance Check): If a query requests merging Live Hardware test bench readings and Synthetic Injection results into a single unlabeled accuracy metric, Diagnostics Service blocks the merge and displays separated provenance-tagged tables.

## **Scenario 12: Manage State Control (Sherif Tarek, Eng. Khaled Nabil)**

Real Context: Breaker CB-01 (Conveyor M-01) during jam overload, physical repair \| Subsystem: Control Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. Between 03:05 PM and 03:14 PM, Sherif Tarek resets CB-01 twice after conveyor overloads, and a 3rd consecutive Feeder Overload Spike hits CB-01 without a maintenance inspection log. | 2\. Control Service increments consecutive trip counter to 3, automatically transitions CB-01 to Locked by Maintenance, emits a Critical 3-strike lockout alert via INotification, tags CB-01 zero-current telemetry as "locked", and writes audit entry AUD-5521. |
| 3\. At 03:15 PM, Sherif attempts to re-energize CB-01 remotely. | 4\. Blocks energization and displays "Blocked: 3-Strike Overload Auto-Lock active. Maintenance Engineer inspection required." |
| 5\. At 03:20 PM, Eng. Khaled Nabil places CB-01 into Dual-Key Safety Locked before physically clearing the jammed stone and inspecting the motor. | 6\. Verifies Khaled's JWT role, transitions CB-01 to Dual-Key Safety Locked, broadcasts state live to all dashboards, and logs audit entry AUD-5522. |
| 7\. At 03:45 PM, after inspection, Khaled submits Maintenance Key \#1 and Sherif submits Operator Key \#2 to re-energize CB-01. | 8\. Verifies both distinct role confirmations, resets the 3-strike counter, transitions CB-01 to Active, removes the "locked" telemetry tag, and logs AUD-5523. |

### **Alternative Courses**

* Step 7 (Single Key Only): If Sherif submits Operator Key \#2 before Khaled submits Maintenance Key \#1, Control Service keeps CB-01 in Dual-Key Safety Locked and displays "Awaiting Maintenance/Safety confirmation key."  
* Step 5 (Unauthorized Engineer Action): If Khaled tries to unlock a feeder breaker locked by Plant Operator, Control Service rejects the call with HTTP 403 Forbidden.

## **Scenario 13: Manage Notifications (Sherif Tarek, Eng. Khaled Nabil)**

Real Context: Incident Queue with ANOM-7741 (Critical), ANOM-7745 (Warning) \| Auto-Resolution N \= 3 \| Subsystem: Notification Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 02:15 PM, ANOM-7741 arrives from Diagnostics/Localization Services (M-01, CB-01, Broken Rotor Bar, 0.89). | 2\. Maps severity to Critical, enforces wording "Critical: Suspected Broken Rotor Bar on M-01 Conveyor (Branch CB-01)" (0% "confirmed" phrasing), pushes live via WebSocket in 0.4s, and logs mock Push, Email, and Webhook dispatches (IAlertService). |
| 3\. Sherif Tarek opens the Incident Queue and filters by Severity \= Critical and Status \= Open. | 4\. Displays ANOM-7741 at the top of the prioritized queue with suspected machine, branch path, and SHAP link. |
| 5\. At 02:22 PM, temporary overload warning ANOM-7745 on CB-03 sees 3 consecutive normal reading windows (N \= 3). | 6\. Automatically transitions ANOM-7745 to Resolved (Auto), logs system resolution timestamp 2026-12-28 14:22, and updates badge counts live. |

### **Alternative Courses**

* Step 2 (Mock Webhook Timeout): If the mock webhook endpoint times out, Notification Service retries up to 3 times via FastAPI background tasks and records the retry history in the delivery audit table.  
* Step 5 (Manual Clearance): Eng. Khaled manually clears ANOM-7741 after physical inspection; Notification Service records Khaled's user ID, inspection notes, and timestamp.

## **Scenario 14: Manage Centralized AI Monitoring Dashboard (Eng. Khaled Nabil, Sherif Tarek)**

Real Context: Live Plant Monitoring on Local LAN (\<=5s latency target, \<=2 interactions usability target) \| Subsystem: Operations Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 02:15 PM, Eng. Khaled Nabil (role: engineer) is on the Dashboard Home Screen when MQTT frame WIN-141508 triggers ANOM-7741. | 2\. Renders Engineer-only diagnostic panels (hiding Admin model/config tabs) and updates live waveform plots, SciPy harmonic bars, Virtual Sensor health cards, and the Critical alert badge within 2.8 seconds of MQTT arrival (\<=5s target). |
| 3\. Khaled performs Click 1 on alert ANOM-7741, then Click 2 on "Lock CB-01 (LOTO)". | 4\. Navigates directly to the red-highlighted CB-01 branch on the Circuit Topology Graph and opens the breaker LOTO control in exactly 2 interactions (\<=2 NFR-09 target). |
| 5\. Simultaneously, Sherif Tarek (role: operator) views his Plant Operator Dashboard. | 6\. Displays real-time feeder capacity gauges (F-01: 86.7%), interactive D3 Circuit Topology Graph with CB-01 highlighted in red, and the prioritized incident queue synced via WebSockets. |

### **Alternative Courses**

* Step 2 (Unauthorized Tab Attempt): If Khaled manually types /admin/settings in the browser, Operations Service blocks route rendering and redirects to his authorized workspace while backend APIs return HTTP 403\.

## **Scenario 15: Manage System Administration (Hossam El-Din, System Administrator)**

Real Context: Admin Hossam El-Din (role: admin, Session: JWT-ADM-001) \| Local Factory Server 192.168.10.20 (Disconnected from WAN) \| Subsystem: Admin Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 06:45 AM, Hossam El-Din runs docker compose up \-d on the local factory LAN server (no internet access). | 2\. Starts Mosquitto MQTT, all FastAPI microservices, PostgreSQL/SQLite, and React Dashboard on an isolated Docker bridge network, passing all container health checks. |
| 3\. At 04:30 PM, Hossam opens System Administration (ISystemAdmin) to inspect platform health. | 4\. Displays MQTT throughput (10.2 msg/sec), inference latency percentiles (p50: 41 ms, p95: 94 ms, p99: 128 ms \<= 150 ms), and chronological login/LOTO audit logs. |
| 5\. Hossam adjusts the Tier-1 z-score threshold from 3.0 to 2.8, switches active deep model to PyTorch 1D-CNN \+ Bi-GRU, and clicks Apply Runtime Config. | 6\. Validates parameter bounds, pushes live config to Diagnostics Service with zero container rebuilds or restarts, and records the admin change in the audit log. |

### **Alternative Courses**

* Step 5 (Out-of-Range Input): If Hossam accidentally enters z-score threshold \= \-1.5, Admin Service returns HTTP 400 Bad Request ("Threshold must be between 1.0 and 6.0") and retains 3.0.  
* Step 1 (Service Container Crash Test): If Diagnostics container restarts mid-stream, Docker Compose restarts it automatically and MQTT QoS 1 delivers queued unprocessed windows with zero lost messages.

## **Scenario 16: Manage Shift Handover (Eng. Khaled Nabil, Sherif Tarek)**

Real Context: End of Day Shift (07:00 AM – 07:00 PM, 2026-12-28) \| Incoming Night Shift Operator: Mostafa Adel \| Subsystem: Operations Service

| Actor Intentions | System Responsibility |
| :---- | :---- |
| 1\. At 03:40 PM, while resolving alert ANOM-7741 on M-01, Eng. Khaled Nabil selects Verified Physical Root Cause \= "Conveyor Material Jam, Worn Bearing", adds notes "Swapped M-01 with warehouse spare motor SP-M04; bearing puller jaws cracked", and logs Spare Consumed \= 1x 15kW Motor (SP-M04) and Damaged Tool \= 1x 3-Jaw Bearing Puller. | 2\. Stores the verified physical label linked to original AI prediction ANOM-7741 for future model retraining, marks the alert Resolved, and queues SP-M04 and 3-Jaw Bearing Puller for the shift Purchasing Summary. |
| 3\. At 07:00 PM (12-hour shift changeover), the scheduled handover job runs automatically. | 4\. Compiles immutable Shift Handover Report SHR-20261228-DAY summarizing Peak kVA (94 kVA), 3 overload trips on CB-01, 32 min diesel generator idle time, 3 LOTO transitions, verified root causes, and a flagged Purchasing Summary (SP-M04 rewind needed, Replace 3-Jaw Bearing Puller). |
| 5\. Incoming Night Shift Operator Mostafa Adel opens SHR-20261228-DAY and clicks "Export PDF". | 6\. Downloads the structured PDF handover report and displays the flagged Purchasing items to Admin/Management. |

### **Alternative Courses**

* Step 1 (Missing Root Cause): If Khaled clicks "Resolve Alert" without selecting a verified physical root-cause category, Operations Service prevents closure and displays "Please select a verified physical root cause for retraining audit."

