# 🚀 Scripts de Automatización para PostgreSQL

Este repositorio contiene un conjunto de **scripts Bash** diseñados para automatizar tareas comunes de **respaldo (`pg_dump`)** y **restauración (`psql`)** de bases de datos PostgreSQL.

Los scripts dependen de un archivo de configuración `.env` para las credenciales y de la utilidad interactiva **`fzf`** para la selección rápida de archivos de respaldo.

---

## 📋 Requisitos

Asegúrate de tener lo siguiente instalado en tu sistema antes de usar los scripts:

1. **Utilidades del cliente PostgreSQL:** Debes tener instalados los comandos de cliente de PostgreSQL (`psql`, `pg_dump`, `dropdb`, `createdb`).
2. **fzf (Fuzzy Finder):** Necesario para la selección interactiva de archivos de respaldo durante la restauración.

   * **Debian/Ubuntu:**

     ```bash
     sudo apt install fzf
     ```
   * **macOS (Homebrew):**

     ```bash
     brew install fzf
     ```

---

## 📂 Estructura del Proyecto

Estructura mínima del proyecto:

```
.
├── .env                     # Archivo de configuración (editar con tus credenciales)
├── restore-pg-backup.sh     # Script para restaurar una base de datos PostgreSQL
├── create-pg-backup.sh      # Script para crear un respaldo de PostgreSQL
└── README.md                # Este archivo
```

> 📌 **Nota:** El directorio donde se almacenan los respaldos (`Dump_Files/` o el que se configure en `.env`) se creará automáticamente la primera vez que ejecutes un script.

---

## ⚙️ Configuración

Los detalles de conexión a la base de datos se gestionan a través del archivo **`.env`**.

### **Paso 1: Editar el archivo `.env`**

El proyecto incluye un archivo `.env` de ejemplo. Solo necesitas modificarlo con tus credenciales.
Si alguna variable está vacía o no existe, se usará un valor por defecto.

```ini
# .env

# --- CONFIGURACIÓN DE POSTGRESQL ---
# Host del servidor de la base de datos. Por defecto: localhost
DB_HOST="localhost"

# Puerto de PostgreSQL. Por defecto: 5432
DB_PORT="5432"

# Usuario para la conexión. Por defecto: postgres
DB_USERNAME="postgres"

# Carpeta donde se guardarán/leerán los dumps. Por defecto: Dump_Files
DUMP_FOLDER_NAME="Dump_Files"
```

### **Paso 2: Dar permisos de ejecución**

Asegúrate de que ambos scripts tengan permisos de ejecución:

```bash
chmod +x restore-pg-backup.sh create-pg-backup.sh
```

---

## 🚀 Uso

### 1. Crear un Respaldo (`create-pg-backup.sh`)

Ejecuta:

```bash
./create-pg-backup.sh
```

* Solicita el nombre de la base de datos de origen.

* Verifica que exista la carpeta de respaldos (la crea si no existe).

* Genera un archivo con nombre único en el formato:

  ```
  [nombre_base]_dump_[YYMMDD]_[HHMMSS]
  ```

  Ejemplo: `mi_app_dump_250925_213000`

* Muestra un mensaje de éxito con la ruta completa del archivo.

---

### 2. Restaurar una Base de Datos (`restore-pg-backup.sh`)

Ejecuta:

```bash
./restore-pg-backup.sh
```

**Flujo de ejecución:**

1. **Selección del respaldo:** Lista los archivos disponibles en la carpeta definida en `.env` usando `fzf`.
2. **Base de datos destino:** Solicita el nombre de la base de datos donde se restaurará el respaldo.
3. **Eliminar y recrear:** Elimina la base de datos destino (si existe) y la crea nuevamente.
4. **Restauración:** Carga el respaldo seleccionado en la base de datos destino.
