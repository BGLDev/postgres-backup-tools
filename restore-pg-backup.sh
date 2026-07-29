#!/bin/bash
# --- ANSI COLOR CODES ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color (reset color)

# --- SCRIPT RELATIVE PATH ---
# Determine the directory where this script is located (for portability).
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
for k, v in data.items():
    if v.get('ALLOW_RESTORE', True):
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
        echo -e "${RED}❌  No environments enabled for restore in '$(basename "$ENV_JSON_FILE")' (all are marked ALLOW_RESTORE: false, or none are defined).${NC}"
        exit 1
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

# Define the dump folder location (same level as the script)
DB_DUMP_DIR="$SCRIPT_DIR/$DUMP_FOLDER"

# ==================================
#         SCRIPT FUNCTIONS
# ==================================

# Function to check dependencies (fzf) and directories.
check_dependencies_and_paths() {
    # 1. Check if fzf is installed
    if ! command -v fzf &> /dev/null
    then
        echo -e "${RED}❌  ERROR:${NC} 'fzf' utility is not installed. Please install it (e.g., sudo apt install fzf) to use this script."
        exit 1
    fi

    # 2. Create the dump directory if it doesn't exist
    if [ ! -d "$DB_DUMP_DIR" ]; then
        echo -e "${YELLOW}⚠️   Dump directory './$DUMP_FOLDER' does not exist. Creating...${NC}"
        if ! mkdir -p "$DB_DUMP_DIR"; then
            echo -e "${RED}❌  Fatal ERROR:${NC} Could not create directory './$DUMP_FOLDER'. Check permissions."
            exit 1
        fi
    fi
}

# Function to select the dump file using fzf.
select_dump_file() {
    # Define multi-line header message
    local HEADER_MESSAGE=$(cat <<-EOF
--------------------------------------------------------
⬇️  Select a DUMP (Use arrows or writing)
--------------------------------------------------------
EOF
)
    
    # Use a subshell to first print header message and then the file list to fzf.
    DB_DUMP_NAME=$( (
        printf "%s\n" "$HEADER_MESSAGE"
        # Pipeline: find -> sed (remove path) -> sort -> fzf
        find "$DB_DUMP_DIR" -maxdepth 1 -type f -name '*_dump*' 2>/dev/null | sed "s|$DB_DUMP_DIR/||" | sort
    ) | fzf --header-lines 3 )

    if [ -z "$DB_DUMP_NAME" ]; then
        echo -e "${RED}❌  Restoration canceled or no file selected.${NC}"
        exit 1
    fi
    
    # Define the full path (needed for psql)
    export DUMP_PATH="$DB_DUMP_DIR/$DB_DUMP_NAME"
    export DB_DUMP_NAME
    
    echo -e "${GREEN}✅  Selected dump: ${MAGENTA}$DB_DUMP_NAME${NC}"
    echo ""
}

# Function to drop the database (with in-use handling).
drop_database() {
    local db_name=$1
    echo -e "${CYAN}⚙️   Attempting to drop database '$db_name'...${NC}"
    local OUTPUT
  
    # 1. Normal drop attempt
    OUTPUT=$(dropdb --if-exists --host="$HOST" --port="$PORT" --username="$USERNAME" "$db_name" 2>&1)
    
    # 2. Handle error if database is being accessed
    if echo "$OUTPUT" | grep -Eq "being accessed by other users|está siendo utilizada por otros usuarios|se está usando"; then
        # Prompt in yellow (YELLOW)
        read -p "$(echo -e "${YELLOW}🔪  Database is in use. Force drop? (y/n): ${NC}")" CONFIRM
        if [[ "$CONFIRM" == "y" || "$CONFIRM" == "Y" ]]; then
            echo -e "${YELLOW}⚠️   Forcing drop...${NC}"
            dropdb --host="$HOST" --force --port="$PORT" --username="$USERNAME" "$db_name"
        else
            echo -e "${RED}❌  Cancelled by user.${NC}"
            exit 1
        fi
    elif [ $? -ne 0 ]; then
        echo -e "${RED}❌  Fatal ERROR:${NC} El borrado falló por una razón desconocida. Output del error:\n$OUTPUT"
        exit 1
    fi
}

# Function to create the database.
create_database() {
    local db_name=$1
    echo -e "${CYAN}🔨  Creating database '$db_name'...${NC}"
    if ! createdb -T template0 --host="$HOST" --port="$PORT" --username="$USERNAME" "$db_name" 2>&1; then
        echo -e "${RED}❌  ERROR creating database. Check credentials or permissions.${NC}"
        exit 1
    fi
}

# Function to restore the data.
restore_data() {
    local db_name=$1
    local dump_path=$2
    local dump_name=$3
    
    echo -e "${CYAN}📥  Restoring '${MAGENTA}$dump_name${CYAN}' into '${MAGENTA}$db_name${CYAN}'...${NC}"
    if psql --host="$HOST" --port="$PORT" --username="$USERNAME" "$db_name" < "$dump_path" 2>&1; then
        echo -e "${GREEN}✅  Restoration completed.${NC}"
    else
        echo -e "${RED}❌  ERROR during data restoration.${NC}"
        exit 1
    fi
}

# ==================================
#           MAIN EXECUTION
# ==================================
# 1. Checks and dump selection
check_dependencies_and_paths
select_dump_file # Sets DUMP_PATH and DB_DUMP_NAME

# 2. User input
if [ -n "$DB_NAME" ]; then
    echo -e "${CYAN}📦  Using database from environment: ${MAGENTA}$DB_NAME${NC}"
else
    # Prompt in cyan (CYAN)
    read -p "$(echo -e "${CYAN}Enter the DATABASE NAME to restore: ${NC}")" DB_NAME
fi

if [ -z "$DB_NAME" ]; then
    echo -e "${RED}❌  Cancelled. Database name cannot be empty.${NC}"
    exit 1
fi

# 3. Restoration process
drop_database "$DB_NAME"
create_database "$DB_NAME"
restore_data "$DB_NAME" "$DUMP_PATH" "$DB_DUMP_NAME"
