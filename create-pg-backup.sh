#!/bin/bash
# --- ANSI COLOR CODES ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color (reset color)

# --- SCRIPT RELATIVE PATH ---
# Determine the directory where this script is located.
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"

# --- CONFIGURATION SOURCE ---
ENV_JSON_FILE="$SCRIPT_DIR/environments.json"

# Function to load environment variables for the selected project from
# environments.json (single file, one JSON object per environment).
select_environment() {
    if [ ! -f "$ENV_JSON_FILE" ]; then
        echo -e "${YELLOW}⚠️   '$(basename "$ENV_JSON_FILE")' not found. Using default values.${NC}"
        return
    fi

    local json_output
    json_output=$(python3 -c "
import json, sys
with open(sys.argv[1]) as f:
    data = json.load(f)
for k in data.keys():
    print(k)
" "$ENV_JSON_FILE" 2>&1)

    if [ $? -ne 0 ]; then
        echo -e "${RED}❌  Fatal ERROR:${NC} '$(basename "$ENV_JSON_FILE")' is not valid JSON."
        echo -e "$json_output"
        exit 1
    fi

    local envs=()
    while IFS= read -r line; do
        [ -n "$line" ] && envs+=("$line")
    done <<< "$json_output"

    if [ ${#envs[@]} -eq 0 ]; then
        echo -e "${YELLOW}⚠️   '$(basename "$ENV_JSON_FILE")' has no environments defined. Using default values.${NC}"
        return
    fi

    local selected_env
    if [ ${#envs[@]} -eq 1 ]; then
        selected_env="${envs[0]}"
        echo -e "${CYAN}⚙️   Using environment: ${MAGENTA}$selected_env${NC}"
    else
        echo -e "${CYAN}⚙️   Available environments:${NC}"
        local i=1
        for e in "${envs[@]}"; do
            echo -e "   ${MAGENTA}$i)${NC} $e"
            i=$((i+1))
        done

        local choice
        read -p "$(echo -e "${CYAN}Select environment number: ${NC}")" choice

        if ! [[ "$choice" =~ ^[0-9]+$ ]] || [ "$choice" -lt 1 ] || [ "$choice" -gt ${#envs[@]} ]; then
            echo -e "${RED}❌  Invalid selection.${NC}"
            exit 1
        fi

        selected_env="${envs[$((choice-1))]}"
    fi

    local exports
    exports=$(python3 -c "
import json, re, sys
with open(sys.argv[1]) as f:
    data = json.load(f)
env = data.get(sys.argv[2], {})
for k, v in env.items():
    if k == 'ALLOW_RESTORE' or v is None:
        continue
    if not re.match(r'^[A-Za-z_][A-Za-z0-9_]*\$', k):
        print(f'Invalid variable name: {k}', file=sys.stderr)
        sys.exit(1)
    v = str(v).replace(\"'\", \"'\\\\''\")
    print(f\"export {k}='{v}'\")
" "$ENV_JSON_FILE" "$selected_env")

    if [ $? -ne 0 ]; then
        echo -e "${RED}❌  Fatal ERROR:${NC} Could not load environment '$selected_env' from '$(basename "$ENV_JSON_FILE")'."
        exit 1
    fi

    eval "$exports"
}

# --- LOAD CONFIGURATION ---
select_environment

# --- APPLY DEFAULT VALUES ---
# If a variable from .env is empty or missing, assign a default value.
HOST="${DB_HOST:-localhost}"           # Default: localhost
PORT="${DB_PORT:-5432}"                # Default: 5432
USERNAME="${DB_USERNAME:-postgres}"    # Default: postgres
DUMP_FOLDER="${DUMP_FOLDER_NAME:-Dump_Files}" # Default: Dump_Files

# Define the dump folder location using the variable (with default applied).
DB_DUMP_DIR="$SCRIPT_DIR/$DUMP_FOLDER"

# ==================================
#         SCRIPT FUNCTIONS
# ==================================

# Function to check and create the dumps directory.
check_directory() {
    # Create the dump directory if it doesn't exist
    if [ ! -d "$DB_DUMP_DIR" ]; then
        echo -e "${YELLOW}⚠️   Dump directory './$DUMP_FOLDER' does not exist. Creating...${NC}"
        if ! mkdir -p "$DB_DUMP_DIR"; then
            echo -e "${RED}❌  Fatal ERROR:${NC} Could not create directory './$DUMP_FOLDER'. Check permissions."
            exit 1
        fi
    fi
}

# Function to generate a unique filename with date/time.
generate_dump_name() {
    local db_name=$1
    
    # Format: YYMMDD_HHMMSS
    local TIMESTAMP=$(date +%y%m%d_%H%M%S)
    
    # Filename: db_name + _dump_ + timestamp
    DB_DUMP_NAME="${db_name}_dump_${TIMESTAMP}"
    DUMP_PATH="$DB_DUMP_DIR/$DB_DUMP_NAME"
    
    export DB_DUMP_NAME
    export DUMP_PATH
}

# Function to check that the local pg_dump is not older than the server, and
# pick the matching versioned binary. Debian/Ubuntu's pg_wrapper resolves bare
# "pg_dump" to the locally installed cluster's version, which can be older
# than the remote server even when a newer client package is installed.
check_pg_version_compatibility() {
    local db_name=$1

    local server_version_num
    server_version_num=$(psql --host="$HOST" --port="$PORT" --username="$USERNAME" -d "$db_name" -tAc "SHOW server_version_num;" 2>/dev/null)

    if [ -z "$server_version_num" ]; then
        echo -e "${YELLOW}⚠️   Could not check server version (connection failed). Continuing...${NC}"
        PG_DUMP_BIN="pg_dump"
        export PG_DUMP_BIN
        return
    fi

    local server_major=$((server_version_num / 10000))
    local versioned_bin="/usr/lib/postgresql/${server_major}/bin/pg_dump"

    if [ -x "$versioned_bin" ]; then
        PG_DUMP_BIN="$versioned_bin"
    else
        PG_DUMP_BIN="pg_dump"
        local client_major
        client_major=$(pg_dump --version | grep -oE '[0-9]+' | head -n1)
        if [ "$client_major" -lt "$server_major" ]; then
            echo -e "${RED}❌  Version mismatch:${NC} server is PostgreSQL ${MAGENTA}$server_major${NC}, but local pg_dump is ${MAGENTA}$client_major${NC}."
            echo -e "${YELLOW}   pg_dump cannot back up a server newer than itself. Install the matching client:${NC}"
            echo -e "${CYAN}   sudo apt-get update && sudo apt-get install -y postgresql-client-${server_major}${NC}"
            exit 1
        fi
    fi
    export PG_DUMP_BIN
}

# Function to create the database dump.
create_dump() {
    local db_name=$1
    local dump_path=$2
    local dump_name=$3
    
    echo -e "${CYAN}💾  Creating dump for database ${MAGENTA}'$db_name'${CYAN}...${NC}"
    echo -e "${CYAN}    Saving in ./$DUMP_FOLDER as: ${MAGENTA}$dump_name${NC}"

    # Run pg_dump. If it fails (database does not exist or connection error), the 'if' will detect it.
    if "$PG_DUMP_BIN" --host="$HOST" --port="$PORT" --username="$USERNAME" "$db_name" > "$dump_path"; then
        echo -e "${GREEN}✅  Dump successfully created:${NC} ${MAGENTA}$dump_name${NC}"
    else
        # Capture exit status for the error.
        echo -e "${RED}❌  ERROR:${NC} Failed to create dump for database ${MAGENTA}'$db_name'${NC}."
        echo -e "${RED}   Check that the database exists and the credentials are correct.${NC}"
        rm -f "$dump_path" # Remove incomplete file if it exists
        exit 1
    fi
}


# ==================================
#           MAIN EXECUTION
# ==================================

# 1. User input
if [ -n "$DB_NAME" ]; then
    echo -e "${CYAN}📦  Using database from environment: ${MAGENTA}$DB_NAME${NC}"
else
    # Prompt in cyan (CYAN)
    read -p "$(echo -e "${CYAN}Enter the DATABASE NAME for backup: ${NC}")" DB_NAME
fi

if [ -z "$DB_NAME" ]; then
    echo -e "${RED}❌  Cancelled. Database name cannot be empty.${NC}"
    exit 1
fi

# 2. Preparation
check_pg_version_compatibility "$DB_NAME"
check_directory
generate_dump_name "$DB_NAME" # Sets DB_DUMP_NAME and DUMP_PATH

# 3. Create the dump
create_dump "$DB_NAME" "$DUMP_PATH" "$DB_DUMP_NAME"
