BEGIN;

DO $$
DECLARE
    v_table_count INT;
    v_breaker UUID := gen_random_uuid();
    v_session1 UUID := gen_random_uuid();
    v_session2 UUID := gen_random_uuid();
    v_user1 UUID := gen_random_uuid();
    v_user2 UUID := gen_random_uuid();
    v_node UUID := gen_random_uuid();
    v_win UUID := gen_random_uuid();
    v_ts TIMESTAMPTZ := '2026-12-31T01:00:00Z';
    v_rms_count INT;
    v_wf_count INT;
    v_event UUID := gen_random_uuid();
    v_rejected BOOLEAN;
BEGIN
    SELECT COUNT(*) INTO v_table_count
    FROM information_schema.tables
    WHERE table_type = 'BASE TABLE'
      AND table_schema IN (
          'user_db', 'topology_db', 'admin_db', 'telemetry_db',
          'diagnostics_db', 'localization_db', 'control_db',
          'notification_db', 'operations_db'
      );

    IF v_table_count <> 29 THEN
        RAISE EXCEPTION 'Expected 29 tables, found %', v_table_count;
    END IF;
    RAISE NOTICE 'PASS [0/6]: Found all 29 tables across 9 isolated schemas.';

    INSERT INTO control_db.breaker_states (breaker_id, status, updated_at)
    VALUES (v_breaker, 'DUAL_KEY_SAFETY_LOCKED', v_ts);

    INSERT INTO control_db.loto_sessions (session_id, breaker_id, started_at, closed_at)
    VALUES (v_session1, v_breaker, v_ts, NULL);

    v_rejected := FALSE;
    BEGIN
        INSERT INTO control_db.loto_sessions (session_id, breaker_id, started_at, closed_at)
        VALUES (v_session2, v_breaker, v_ts, NULL);
    EXCEPTION WHEN unique_violation THEN
        v_rejected := TRUE;
    END;

    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL [1/6]: Second open LOTO session was not rejected';
    END IF;

    UPDATE control_db.loto_sessions SET closed_at = v_ts + INTERVAL '5 minutes' WHERE session_id = v_session1;
    INSERT INTO control_db.loto_sessions (session_id, breaker_id, started_at, closed_at)
    VALUES (v_session2, v_breaker, v_ts + INTERVAL '6 minutes', NULL);
    RAISE NOTICE 'PASS [1/6]: Concurrent open LOTO session rejected; new session allowed after close.';

    INSERT INTO control_db.key_confirmations (confirmation_id, loto_session_id, role, user_id, confirmed_at)
    VALUES (gen_random_uuid(), v_session2, 'PlantOperator', v_user1, v_ts);

    v_rejected := FALSE;
    BEGIN
        INSERT INTO control_db.key_confirmations (confirmation_id, loto_session_id, role, user_id, confirmed_at)
        VALUES (gen_random_uuid(), v_session2, 'MaintenanceEngineer', v_user1, v_ts);
    EXCEPTION WHEN unique_violation THEN
        v_rejected := TRUE;
    END;

    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL [2/6]: Same user confirming two roles was not rejected';
    END IF;

    v_rejected := FALSE;
    BEGIN
        INSERT INTO control_db.key_confirmations (confirmation_id, loto_session_id, role, user_id, confirmed_at)
        VALUES (gen_random_uuid(), v_session2, 'PlantOperator', v_user2, v_ts);
    EXCEPTION WHEN unique_violation THEN
        v_rejected := TRUE;
    END;

    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL [2/6]: Duplicate role in same session was not rejected';
    END IF;

    INSERT INTO control_db.key_confirmations (confirmation_id, loto_session_id, role, user_id, confirmed_at)
    VALUES (gen_random_uuid(), v_session2, 'MaintenanceEngineer', v_user2, v_ts);
    RAISE NOTICE 'PASS [2/6]: Dual-key enforces distinct users and distinct roles per LOTO session.';

    INSERT INTO telemetry_db.telemetry_windows (window_id, node_id, provenance, started_at)
    VALUES (v_win, v_node, 'live', v_ts);

    INSERT INTO telemetry_db.rms_frames (
        frame_id, timestamp, window_id, node_id, seq, provenance,
        voltage, current, power_w, energy_kwh, frequency_hz, power_factor, branch_locked
    ) VALUES (
        gen_random_uuid(), v_ts, v_win, v_node, 1001, 'live',
        220.5, 12.4, 2734.2, 41.8, 50.0, 0.96, FALSE
    ) ON CONFLICT (node_id, seq, timestamp) DO NOTHING;

    INSERT INTO telemetry_db.rms_frames (
        frame_id, timestamp, window_id, node_id, seq, provenance,
        voltage, current, power_w, energy_kwh, frequency_hz, power_factor, branch_locked
    ) VALUES (
        gen_random_uuid(), v_ts, v_win, v_node, 1001, 'live',
        220.5, 12.4, 2734.2, 41.8, 50.0, 0.96, FALSE
    ) ON CONFLICT (node_id, seq, timestamp) DO NOTHING;

    SELECT COUNT(*) INTO v_rms_count
    FROM telemetry_db.rms_frames
    WHERE node_id = v_node AND seq = 1001 AND timestamp = v_ts;

    IF v_rms_count <> 1 THEN
        RAISE EXCEPTION 'FAIL [3/6]: Expected 1 RMS frame, found %', v_rms_count;
    END IF;

    INSERT INTO telemetry_db.waveform_windows (
        waveform_id, captured_at, telemetry_window_id, node_id, seq, provenance, sample_rate_hz, samples
    ) VALUES (
        gen_random_uuid(), v_ts, v_win, v_node, 2001, 'live', 4000, '[0.1, 0.2, 0.3]'::jsonb
    ) ON CONFLICT (node_id, seq, captured_at) DO NOTHING;

    INSERT INTO telemetry_db.waveform_windows (
        waveform_id, captured_at, telemetry_window_id, node_id, seq, provenance, sample_rate_hz, samples
    ) VALUES (
        gen_random_uuid(), v_ts, v_win, v_node, 2001, 'live', 4000, '[0.1, 0.2, 0.3]'::jsonb
    ) ON CONFLICT (node_id, seq, captured_at) DO NOTHING;

    SELECT COUNT(*) INTO v_wf_count
    FROM telemetry_db.waveform_windows
    WHERE node_id = v_node AND seq = 2001 AND captured_at = v_ts;

    IF v_wf_count <> 1 THEN
        RAISE EXCEPTION 'FAIL [3/6]: Expected 1 waveform window, found %', v_wf_count;
    END IF;
    RAISE NOTICE 'PASS [3/6]: RMS frame and waveform QoS 1 deduplication stored exactly 1 row each.';

    INSERT INTO notification_db.alerts (alert_id, event_id, branch_path, fault_class, severity, status, provenance, message)
    VALUES (gen_random_uuid(), NULL, 'B1/LOTO', 'LOTO', 'HIGH', 'OPEN', 'live', 'LOTO 1'),
           (gen_random_uuid(), NULL, 'B2/LOTO', 'LOTO', 'HIGH', 'OPEN', 'live', 'LOTO 2'),
           (gen_random_uuid(), v_event, 'B1/M1', 'OVERLOAD', 'CRITICAL', 'OPEN', 'live', 'Fault 1');

    v_rejected := FALSE;
    BEGIN
        INSERT INTO notification_db.alerts (alert_id, event_id, branch_path, fault_class, severity, status, provenance, message)
        VALUES (gen_random_uuid(), v_event, 'B1/M1', 'OVERLOAD', 'CRITICAL', 'OPEN', 'live', 'Fault 1 Dup');
    EXCEPTION WHEN unique_violation THEN
        v_rejected := TRUE;
    END;

    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL [4/6]: Duplicate non-null alerts.event_id was not rejected';
    END IF;
    RAISE NOTICE 'PASS [4/6]: alerts.event_id allows multiple NULLs and rejects duplicate event_id.';
END;
$$;

DO $$
BEGIN
    SET LOCAL ROLE voltx_user_svc;

    PERFORM 1 FROM user_db.users LIMIT 1;

    BEGIN
        PERFORM 1 FROM topology_db.topology_nodes LIMIT 1;
        RAISE EXCEPTION 'FAIL [5/6]: schema isolation violated';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'PASS [5/6]: schema isolation enforced (voltx_user_svc blocked from topology_db).';
    END;

    PERFORM public.time_bucket('1 minute', TIMESTAMPTZ '2026-12-31T01:00:00Z');
    RAISE NOTICE 'PASS [6/6]: service role can execute TimescaleDB functions in public schema.';

    RESET ROLE;
END;
$$;

ROLLBACK;