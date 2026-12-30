CREATE TABLE user_db.users (
    user_id UUID PRIMARY KEY,
    username VARCHAR(100) NOT NULL UNIQUE,
    email VARCHAR(255) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    role VARCHAR(50) NOT NULL,
    status VARCHAR(30) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE user_db.token_blocklist (
    token_id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES user_db.users(user_id) ON DELETE CASCADE,
    purpose VARCHAR(30) NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE topology_db.topology_graphs (
    graph_id UUID PRIMARY KEY,
    area_id UUID NOT NULL,
    version INT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE topology_db.topology_nodes (
    node_id UUID PRIMARY KEY,
    graph_id UUID NOT NULL REFERENCES topology_db.topology_graphs(graph_id) ON DELETE CASCADE,
    parent_id UUID REFERENCES topology_db.topology_nodes(node_id),
    node_type VARCHAR(30) NOT NULL,
    name VARCHAR(120) NOT NULL,
    status VARCHAR(30) NOT NULL,
    rated_power_kw DECIMAL,
    nominal_current_a DECIMAL,
    phase_count INT,
    impedance_weight DECIMAL,
    rated_kva DECIMAL,
    rated_current_a DECIMAL,
    max_capacity_kva DECIMAL,
    current_load_kva DECIMAL,
    load_kva DECIMAL
);

CREATE TABLE topology_db.registration_requests (
    request_id UUID PRIMARY KEY,
    feeder_id UUID NOT NULL REFERENCES topology_db.topology_nodes(node_id),
    machine_id UUID NOT NULL REFERENCES topology_db.topology_nodes(node_id),
    load_kva DECIMAL NOT NULL,
    queued_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE admin_db.system_configs (
    version INT PRIMARY KEY,
    active_model VARCHAR(60) NOT NULL,
    sensitivity DECIMAL NOT NULL,
    window_length_sec INT NOT NULL,
    severity_map JSONB NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE admin_db.audit_entries (
    audit_id UUID PRIMARY KEY,
    actor_id UUID NOT NULL,
    action TEXT NOT NULL,
    timestamp TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE admin_db.health_metrics (
    metric_id UUID NOT NULL,
    captured_at TIMESTAMPTZ NOT NULL,
    messages_per_sec DECIMAL NOT NULL,
    latency_p50_ms DECIMAL NOT NULL,
    latency_p95_ms DECIMAL NOT NULL,
    PRIMARY KEY (metric_id, captured_at)
);

SELECT create_hypertable('admin_db.health_metrics', by_range('captured_at'), if_not_exists => TRUE);

CREATE TABLE telemetry_db.telemetry_windows (
    window_id UUID PRIMARY KEY,
    node_id UUID NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim')),
    started_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE telemetry_db.rms_frames (
    frame_id UUID NOT NULL,
    timestamp TIMESTAMPTZ NOT NULL,
    window_id UUID NOT NULL REFERENCES telemetry_db.telemetry_windows(window_id) ON DELETE CASCADE,
    node_id UUID NOT NULL,
    seq BIGINT NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim')),
    voltage DECIMAL NOT NULL,
    current DECIMAL NOT NULL,
    power_w DECIMAL NOT NULL,
    energy_kwh DECIMAL NOT NULL,
    frequency_hz DECIMAL NOT NULL,
    power_factor DECIMAL NOT NULL,
    branch_locked BOOLEAN NOT NULL DEFAULT FALSE,
    PRIMARY KEY (frame_id, timestamp),
    CONSTRAINT uq_rms_frames_dedup UNIQUE (node_id, seq, timestamp)
);

SELECT create_hypertable('telemetry_db.rms_frames', by_range('timestamp'), if_not_exists => TRUE);

CREATE TABLE telemetry_db.waveform_windows (
    waveform_id UUID NOT NULL,
    captured_at TIMESTAMPTZ NOT NULL,
    telemetry_window_id UUID REFERENCES telemetry_db.telemetry_windows(window_id) ON DELETE SET NULL,
    node_id UUID NOT NULL,
    seq BIGINT NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim')),
    sample_rate_hz INT NOT NULL,
    samples JSONB NOT NULL,
    PRIMARY KEY (waveform_id, captured_at),
    CONSTRAINT uq_waveform_windows_dedup UNIQUE (node_id, seq, captured_at)
);

SELECT create_hypertable('telemetry_db.waveform_windows', by_range('captured_at'), if_not_exists => TRUE);

CREATE TABLE telemetry_db.harmonic_signatures (
    waveform_id UUID NOT NULL,
    captured_at TIMESTAMPTZ NOT NULL,
    fundamental_a DECIMAL NOT NULL,
    harmonics JSONB NOT NULL,
    thd_percent DECIMAL NOT NULL,
    crest_factor DECIMAL NOT NULL,
    sag_volts DECIMAL NOT NULL,
    sag_percent DECIMAL NOT NULL,
    ramp_symmetry DECIMAL NOT NULL,
    spectrogram JSONB NOT NULL,
    PRIMARY KEY (waveform_id, captured_at),
    FOREIGN KEY (waveform_id, captured_at) REFERENCES telemetry_db.waveform_windows(waveform_id, captured_at) ON DELETE CASCADE
);

CREATE TABLE telemetry_db.edge_node_health (
    node_id UUID PRIMARY KEY,
    status VARCHAR(20) NOT NULL,
    last_seen TIMESTAMPTZ NOT NULL
);

CREATE TABLE diagnostics_db.fault_events (
    event_id UUID PRIMARY KEY,
    asset_id UUID NOT NULL,
    telemetry_window_id UUID,
    waveform_id UUID,
    waveform_captured_at TIMESTAMPTZ,
    event_class VARCHAR(60) NOT NULL,
    severity VARCHAR(20) NOT NULL,
    confidence DECIMAL NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim')),
    model_name VARCHAR(60) NOT NULL,
    features JSONB NOT NULL,
    detected_at TIMESTAMPTZ NOT NULL,
    CONSTRAINT chk_fault_window_present CHECK (telemetry_window_id IS NOT NULL OR waveform_id IS NOT NULL),
    CONSTRAINT chk_fault_waveform_pair CHECK ((waveform_id IS NULL) = (waveform_captured_at IS NULL))
);

CREATE TABLE diagnostics_db.benchmark_reports (
    report_id UUID PRIMARY KEY,
    split_id UUID NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim')),
    metrics JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE localization_db.virtual_sensor_estimates (
    estimate_id UUID NOT NULL,
    timestamp TIMESTAMPTZ NOT NULL,
    area_id UUID NOT NULL,
    machine_id UUID NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim')),
    state VARCHAR(30) NOT NULL,
    power_kw DECIMAL NOT NULL,
    health_percent DECIMAL NOT NULL,
    label VARCHAR(80) NOT NULL,
    PRIMARY KEY (estimate_id, timestamp)
);

SELECT create_hypertable('localization_db.virtual_sensor_estimates', by_range('timestamp'), if_not_exists => TRUE);

CREATE TABLE localization_db.localization_results (
    result_id UUID PRIMARY KEY,
    event_id UUID NOT NULL UNIQUE,
    node_id UUID NOT NULL,
    breaker_id UUID NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim')),
    path TEXT NOT NULL,
    load_share_percent DECIMAL NOT NULL,
    localized_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE localization_db.suspects (
    suspect_id UUID PRIMARY KEY,
    result_id UUID NOT NULL REFERENCES localization_db.localization_results(result_id) ON DELETE CASCADE,
    branch_id UUID NOT NULL,
    machine_id UUID NOT NULL,
    confidence DECIMAL NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim'))
);

CREATE TABLE control_db.breaker_states (
    breaker_id UUID PRIMARY KEY,
    status VARCHAR(40) NOT NULL,
    locked_by UUID,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE control_db.loto_sessions (
    session_id UUID PRIMARY KEY,
    breaker_id UUID NOT NULL REFERENCES control_db.breaker_states(breaker_id),
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    closed_at TIMESTAMPTZ
);

CREATE UNIQUE INDEX uq_loto_sessions_one_open
ON control_db.loto_sessions (breaker_id)
WHERE closed_at IS NULL;

CREATE TABLE control_db.key_confirmations (
    confirmation_id UUID PRIMARY KEY,
    loto_session_id UUID NOT NULL REFERENCES control_db.loto_sessions(session_id) ON DELETE CASCADE,
    role VARCHAR(40) NOT NULL,
    user_id UUID NOT NULL,
    confirmed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_key_confirmations_session_role UNIQUE (loto_session_id, role),
    CONSTRAINT uq_key_confirmations_session_user UNIQUE (loto_session_id, user_id)
);

CREATE TABLE control_db.trip_records (
    branch_id UUID PRIMARY KEY,
    consecutive_trips INT NOT NULL DEFAULT 0,
    last_trip_at TIMESTAMPTZ,
    inspection_logged BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE control_db.loto_audit_entries (
    audit_id UUID PRIMARY KEY,
    breaker_id UUID NOT NULL REFERENCES control_db.breaker_states(breaker_id),
    user_id UUID NOT NULL,
    from_state VARCHAR(40) NOT NULL,
    to_state VARCHAR(40) NOT NULL,
    reason TEXT NOT NULL,
    timestamp TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE notification_db.alerts (
    alert_id UUID PRIMARY KEY,
    machine_id UUID,
    event_id UUID UNIQUE,
    branch_path TEXT NOT NULL,
    fault_class VARCHAR(60) NOT NULL,
    severity VARCHAR(20) NOT NULL,
    status VARCHAR(30) NOT NULL,
    provenance VARCHAR(16) NOT NULL CHECK (provenance IN ('live', 'sim')),
    message TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_by UUID,
    resolved_at TIMESTAMPTZ
);

CREATE TABLE notification_db.delivery_logs (
    delivery_id UUID PRIMARY KEY,
    alert_id UUID NOT NULL REFERENCES notification_db.alerts(alert_id) ON DELETE CASCADE,
    channel VARCHAR(30) NOT NULL,
    recipient VARCHAR(255) NOT NULL,
    status VARCHAR(30) NOT NULL,
    attempts INT NOT NULL,
    attempted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    sent_at TIMESTAMPTZ
);

CREATE TABLE notification_db.normal_window_counters (
    alert_id UUID PRIMARY KEY REFERENCES notification_db.alerts(alert_id) ON DELETE CASCADE,
    consecutive_normal INT NOT NULL DEFAULT 0,
    target_n INT NOT NULL DEFAULT 3
);

CREATE TABLE operations_db.shift_handover_reports (
    report_id UUID PRIMARY KEY,
    shift_start TIMESTAMPTZ NOT NULL,
    shift_end TIMESTAMPTZ NOT NULL,
    suspected_faults INT NOT NULL,
    peak_kva DECIMAL NOT NULL,
    trip_reset_count INT NOT NULL,
    generator_idle_min INT NOT NULL,
    active_locks INT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE operations_db.root_cause_records (
    record_id UUID PRIMARY KEY,
    alert_id UUID NOT NULL,
    ai_prediction VARCHAR(100) NOT NULL,
    verified_cause TEXT NOT NULL,
    engineer_id UUID NOT NULL,
    logged_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE operations_db.spare_consumptions (
    consumption_id UUID PRIMARY KEY,
    alert_id UUID NOT NULL,
    item VARCHAR(120) NOT NULL,
    quantity INT NOT NULL,
    kind VARCHAR(40) NOT NULL,
    logged_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);