#!/usr/bin/env bash
set -euo pipefail

roles=(
  voltx_user_svc
  voltx_topology_svc
  voltx_admin_svc
  voltx_telemetry_svc
  voltx_diagnostics_svc
  voltx_localization_svc
  voltx_control_svc
  voltx_notification_svc
  voltx_operations_svc
)

for role in "${roles[@]}"; do
  secret_file="/run/secrets/${role}_password"
  env_var="${role^^}_PASSWORD"
  if [[ -f "$secret_file" ]]; then
    pwd="$(tr -d '\r' < "$secret_file")"
  elif [[ -n "${!env_var:-}" ]]; then
    pwd="${!env_var}"
  else
    echo "Missing password secret or env var for ${role}" >&2
    exit 1
  fi
  psql -v ON_ERROR_STOP=1 --username "${POSTGRES_USER:-postgres}" --dbname "${POSTGRES_DB:-postgres}" \
    -v role_name="$role" -v role_pwd="$pwd" <<'SQL'
ALTER ROLE :"role_name" WITH PASSWORD :'role_pwd';
SQL
done