# 🚀 PostgreSQL Automation Scripts

This repository contains a set of **Bash scripts** designed to automate common **backup (`pg_dump`)** and **restore (`psql`)** tasks for PostgreSQL databases.

The scripts rely on a single **`environments.json`** file to store one or more project configurations, and the interactive utility **`fzf`** for quick dump file selection.

---

## 📋 Requirements

Make sure you have the following installed on your system before using the scripts:

1. **PostgreSQL Client Utilities:** You need to have PostgreSQL client commands installed (`psql`, `pg_dump`, `dropdb`, `createdb`). If your server runs a newer major version than your installed client, the scripts will tell you exactly which `postgresql-client-<version>` package to install.
2. **fzf (Fuzzy Finder):** Required for interactive dump selection during restore.

   * **Debian/Ubuntu:**

     ```bash
     sudo apt install fzf
     ```
   * **macOS (Homebrew):**

     ```bash
     brew install fzf
     ```
3. **python3:** Used internally to parse `environments.json`. Present by default on almost every Linux/macOS system.

---

## 📂 Project Structure

Minimum project structure:

```
.
├── environments.json.example  # Template, committed to git — copy it to create your real config
├── environments.json          # Your real config (gitignored, contains real hosts/users)
├── restore-pg-backup.sh       # Script to restore a PostgreSQL database
├── create-pg-backup.sh        # Script to create a PostgreSQL backup
└── README.md                  # This file
```

> 📌 **Note:** The dump directory (`Dump_Files/` by default, or whatever `DUMP_FOLDER_NAME` you set per environment) will be created automatically the first time you run a script.

---

## ⚙️ Configuration

All connection details live in a single **`environments.json`** file, in the same directory as the scripts. It is **not** committed to git — only `environments.json.example` is, so the repository never carries real hosts, users, or database names.

### **Step 1: Create your `environments.json` from the example**

```bash
cp environments.json.example environments.json
```

Then edit `environments.json`:

* Remove the `//` comments and the `...` placeholders from the example — they exist only to explain each field and are not valid JSON.
* Rename the top-level keys (`localHost`, `biolanglobal_dev`, ...) to whatever names you want to see in the selection menu — one object per project/environment.
* Fill in real values for each field. Double-check the result is valid JSON (matching braces, commas between fields, no trailing comma before a closing `}`).

Supported fields per environment:

| Field | Required | Description |
|---|---|---|
| `DB_HOST` | No (default: `localhost`) | Database server host. |
| `DB_PORT` | No (default: `5432`) | PostgreSQL port. |
| `DB_USERNAME` | No (default: `postgres`) | Username for the connection. |
| `DUMP_FOLDER_NAME` | No (default: `Dump_Files`) | Folder where dumps are saved/read for this environment. |
| `DB_NAME` | No | Database name. If set, the scripts use it directly and skip the "enter database name" prompt. Leave it as `null` (or omit it) to be asked every time — handy for a `localhost` entry you reuse for different databases. |
| `ALLOW_RESTORE` | No (default: `true`) | Set to `false` to hide this environment from the menu in `restore-pg-backup.sh`. Use it on production environments you never want to overwrite by mistake. It has no effect on `create-pg-backup.sh`. |

The database password is **never** stored in `environments.json` — both scripts always prompt for it interactively (or read it from your `~/.pgpass`), which is how PostgreSQL client tools normally handle credentials.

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

* If `environments.json` defines more than one environment, shows a numbered menu to pick one; if there's only one, it's used automatically.
* Prompts for the source database name — unless `DB_NAME` is already set for the chosen environment.
* Checks that your local `pg_dump` version is compatible with the server, and picks the matching versioned binary automatically if you have several client versions installed.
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

1. **Environment Selection:** Same menu as above, but only shows environments where `ALLOW_RESTORE` isn't `false`.
2. **Dump Selection:** Lists available dumps from that environment's dump folder using `fzf`.
3. **Target Database:** Prompts for the target database name — unless `DB_NAME` is already set for the chosen environment.
4. **Drop & Recreate:** Drops the target database (if it exists) and recreates it.
5. **Restore:** Loads the selected dump into the target database.
