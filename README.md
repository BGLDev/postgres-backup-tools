# 🚀 PostgreSQL Automation Scripts

This repository contains a set of **Bash scripts** designed to automate common **backup (`pg_dump`)** and **restore (`psql`)** tasks for PostgreSQL databases.

The scripts rely on a `.env` configuration file for credentials and the interactive utility **`fzf`** for quick dump file selection.

---

## 📋 Requirements

Make sure you have the following installed on your system before using the scripts:

1. **PostgreSQL Client Utilities:** You need to have PostgreSQL client commands installed (`psql`, `pg_dump`, `dropdb`, `createdb`).
2. **fzf (Fuzzy Finder):** Required for interactive dump selection during restore.

   * **Debian/Ubuntu:**

     ```bash
     sudo apt install fzf
     ```
   * **macOS (Homebrew):**

     ```bash
     brew install fzf
     ```

---

## 📂 Project Structure

Minimum project structure:

```
.
├── .env                     # Example configuration file (edit with your own credentials)
├── restore-pg-backup.sh     # Script to restore a PostgreSQL database
├── create-pg-backup.sh      # Script to create a PostgreSQL backup
└── README.md                # This file
```

> 📌 **Note:** The directory where dumps are stored (`Dump_Files/` or the one configured in `.env`) will be created automatically the first time you run a script.

---

## ⚙️ Configuration

Database connection details are managed through the **`.env`** file.

### **Step 1: Edit the `.env` file**

The project already includes an example `.env` file. Just modify it with your credentials.
If a variable is missing or left empty, a default value will be used.

```ini
# .env

# --- POSTGRESQL CONFIGURATION ---
# Database server host. Default: localhost
DB_HOST="localhost"

# PostgreSQL port. Default: 5432
DB_PORT="5432"

# Username for the connection. Default: postgres
DB_USERNAME="postgres"

# Directory where dumps will be stored/read. Default: Dump_Files
DUMP_FOLDER_NAME="Dump_Files"
```

### **Step 2: Grant execution permissions**

Ensure both scripts have execution permissions:

```bash
chmod +x restore-pg-backup.sh create-pg-backup.sh
```

---

## 🚀 Usage

### 1. Create a Backup (`create-pg-backup.sh`)

Run:

```bash
./create-pg-backup.sh
```

* Prompts for the source database name.

* Ensures the dump folder exists (creates it if missing).

* Generates a uniquely named file in the format:

  ```
  [database_name]_dump_[YYMMDD]_[HHMMSS]
  ```

  Example: `my_app_dump_250925_213000`

* Prints a success message with the exact file path.

---

### 2. Restore a Database (`restore-pg-backup.sh`)

Run:

```bash
./restore-pg-backup.sh
```

**Execution flow:**

1. **Dump Selection:** Lists available dumps from the folder defined in `.env` using `fzf`.
2. **Target Database:** Prompts for the target database name.
3. **Drop & Recreate:** Drops the target database (if it exists) and recreates it.
4. **Restore:** Loads the selected dump into the target database.
