REVOKE CREATE ON SCHEMA public FROM PUBLIC;

DO $$
DECLARE
    svc RECORD;
BEGIN
    FOR svc IN
        SELECT * FROM (VALUES
            ('voltx_user_svc', 'user_db'),
            ('voltx_topology_svc', 'topology_db'),
            ('voltx_admin_svc', 'admin_db'),
            ('voltx_telemetry_svc', 'telemetry_db'),
            ('voltx_diagnostics_svc', 'diagnostics_db'),
            ('voltx_localization_svc', 'localization_db'),
            ('voltx_control_svc', 'control_db'),
            ('voltx_notification_svc', 'notification_db'),
            ('voltx_operations_svc', 'operations_db')
        ) AS t(role_name, schema_name)
    LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = svc.role_name) THEN
            EXECUTE format('CREATE ROLE %I LOGIN', svc.role_name);
        END IF;
        EXECUTE format('REVOKE ALL ON SCHEMA %I FROM PUBLIC', svc.schema_name);
        EXECUTE format('GRANT USAGE ON SCHEMA %I TO %I', svc.schema_name, svc.role_name);
        EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA %I TO %I', svc.schema_name, svc.role_name);
        EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA %I GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO %I', svc.schema_name, svc.role_name);
        EXECUTE format('ALTER ROLE %I SET search_path TO %I, public', svc.role_name, svc.schema_name);
    END LOOP;
END $$;