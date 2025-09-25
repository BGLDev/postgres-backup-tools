#!/bin/bash

# --- ANSI COLOR CODES ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color (reset color)

# --- LOAD CONFIGURATION (.env) ---
ENV_FILE="$(dirname "${BASH_SOURCE[0]}")/.env"

if [ -f "$ENV_FILE" ]; then
    # Load variables from .env. NOTE: 'export' is not needed inside the .env
    source "$ENV_FILE"
else
    echo -e "${YELLOW}⚠️  Warning: Configuration file '.env' not found. Using all default values.${NC}"
fi

# --- APPLY DEFAULT VALUES ---
# If a variable from .env is empty or missing, assign a default value.
HOST="${DB_HOST:-localhost}"           # Default: localhost
PORT="${DB_PORT:-5432}"                # Default: 5432
USERNAME="${DB_USERNAME:-postgres}"    # Default: postgres
DUMP_FOLDER="${DUMP_FOLDER_NAME:-Dump_Files}" # Default: Dump_Files

# --- SCRIPT RELATIVE PATH ---
# Determine the directory where this script is located.
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"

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

# Function to create the database dump.
create_dump() {
    local db_name=$1
    local dump_path=$2
    local dump_name=$3
    
    echo -e "${CYAN}💾  Creating dump for database ${MAGENTA}'$db_name'${CYAN}...${NC}"
    echo -e "${CYAN}    Saving in ./$DUMP_FOLDER as: ${MAGENTA}$dump_name${NC}"

    # Run pg_dump. If it fails (database does not exist or connection error), the 'if' will detect it.
    if pg_dump --host="$HOST" --port="$PORT" --username="$USERNAME" "$db_name" > "$dump_path"; then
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
# Prompt in cyan (CYAN)
read -p "$(echo -e "${CYAN}Enter the DATABASE NAME for backup: ${NC}")" DB_NAME

if [ -z "$DB_NAME" ]; then
    echo -e "${RED}❌  Cancelled. Database name cannot be empty.${NC}"
    exit 1
fi

# 2. Preparation
check_directory
generate_dump_name "$DB_NAME" # Sets DB_DUMP_NAME and DUMP_PATH

# 3. Create the dump
create_dump "$DB_NAME" "$DUMP_PATH" "$DB_DUMP_NAME"
