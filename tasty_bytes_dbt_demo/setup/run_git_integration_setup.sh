#!/usr/bin/env bash
# Runs git_integration_setup.sql with GitHub credentials taken from the environment.
#
# Values are resolved in this order for each variable:
#   1. Existing environment variable (GH_PERSONAL_USERNAME, GH_PERSONAL_PAT, GH_PERSONAL_ACCOUNT_URL)
#   2. macOS Keychain entry (gh-personal-username, gh-personal-pat, gh-personal-account-url)
#   3. Interactive prompt (the value is then saved to the Keychain for next time)
#
# Usage:
#   ./run_git_integration_setup.sh                 # uses $SNOWFLAKE_CONNECTION (sfseapac-azau_kvenkatraman)
#   ./run_git_integration_setup.sh -c <connection> # overrides with another snow connection

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SQL_FILE="$SCRIPT_DIR/git_integration_setup.sql"

SNOWFLAKE_CONNECTION="sfseapac-azau_kvenkatraman"

while getopts "c:h" opt; do
  case "$opt" in
    c) SNOWFLAKE_CONNECTION="$OPTARG" ;;
    h) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Usage: $0 [-c connection]" >&2; exit 1 ;;
  esac
done

CONNECTION_ARGS=(--connection "$SNOWFLAKE_CONNECTION")

command -v snow >/dev/null || { echo "Error: Snowflake CLI (snow) not found on PATH." >&2; exit 1; }
[[ -f "$SQL_FILE" ]] || { echo "Error: $SQL_FILE not found." >&2; exit 1; }

# resolve_var <ENV_VAR_NAME> <keychain-service> <prompt> <secret:true|false>
resolve_var() {
  local var="$1" service="$2" prompt="$3" secret="$4" value="${!1:-}"

  if [[ -z "$value" ]] && command -v security >/dev/null; then
    value="$(security find-generic-password -s "$service" -w 2>/dev/null || true)"
  fi

  if [[ -z "$value" ]]; then
    if [[ "$secret" == true ]]; then
      read -r -s -p "$prompt: " value; echo
    else
      read -r -p "$prompt: " value
    fi
    [[ -n "$value" ]] || { echo "Error: $var is required." >&2; exit 1; }
    if command -v security >/dev/null; then
      # -U updates the entry if it already exists
      security add-generic-password -U -a "$USER" -s "$service" -w "$value"
      echo "Saved $var to Keychain ($service)."
    fi
  fi

  export "$var=$value"
}

resolve_var GH_PERSONAL_USERNAME    gh-personal-username    "GitHub username"                                 false
resolve_var GH_PERSONAL_PAT         gh-personal-pat         "GitHub personal access token"                   true
resolve_var GH_PERSONAL_ACCOUNT_URL gh-personal-account-url "GitHub account URL (https://github.com/<account>)" false

if [[ ! "$GH_PERSONAL_ACCOUNT_URL" =~ ^https://github\.com/[^/]+/?$ ]]; then
  echo "Error: GH_PERSONAL_ACCOUNT_URL must look like https://github.com/<account> (got '$GH_PERSONAL_ACCOUNT_URL')." >&2
  exit 1
fi

echo "Using Snowflake connection '$SNOWFLAKE_CONNECTION'."
echo "Running $SQL_FILE as GitHub user '$GH_PERSONAL_USERNAME' for $GH_PERSONAL_ACCOUNT_URL ..."
# snow echoes the rendered SQL, so mask the PAT before it reaches the terminal
snow sql -f "$SQL_FILE" --enable-templating STANDARD "${CONNECTION_ARGS[@]}" 2>&1 \
  | GH_PAT="$GH_PERSONAL_PAT" perl -pe 's/\Q$ENV{GH_PAT}\E/********/g'

echo "Verifying created objects ..."
snow sql "${CONNECTION_ARGS[@]}" -q "
  SHOW SECRETS LIKE 'TB_DBT_GIT_SECRET' IN SCHEMA tasty_bytes_dbt_db.integrations;
  SHOW API INTEGRATIONS LIKE 'TB_DBT_GIT_API_INTEGRATION';"

echo "Done."
