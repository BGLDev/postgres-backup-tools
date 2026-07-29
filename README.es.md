# 🚀 Scripts de Automatización para PostgreSQL

Este repositorio contiene un conjunto de **scripts Bash** diseñados para automatizar tareas comunes de **respaldo (`pg_dump`)** y **restauración (`psql`)** de bases de datos PostgreSQL.

Los scripts dependen de un único archivo **`environments.json`** que guarda la configuración de uno o varios proyectos, y de la utilidad interactiva **`fzf`** para la selección rápida de archivos de respaldo.

---

## 📋 Requisitos

Asegúrate de tener lo siguiente instalado en tu sistema antes de usar los scripts:

1. **Utilidades del cliente PostgreSQL:** Debes tener instalados los comandos de cliente de PostgreSQL (`psql`, `pg_dump`, `dropdb`, `createdb`). Si tu servidor usa una versión mayor que la de tu cliente instalado, los scripts te indicarán exactamente qué paquete `postgresql-client-<versión>` instalar.
2. **fzf (Fuzzy Finder):** Necesario para la selección interactiva de archivos de respaldo durante la restauración.

   * **Debian/Ubuntu:**

     ```bash
     sudo apt install fzf
     ```
   * **macOS (Homebrew):**

     ```bash
     brew install fzf
     ```
3. **python3:** Se usa internamente para leer `environments.json`. Viene instalado por defecto en casi cualquier sistema Linux/macOS.

---

## 📂 Estructura del Proyecto

Estructura mínima del proyecto:

```
.
├── environments.json.example  # Plantilla, se sube a git — cópiala para crear tu config real
├── environments.json          # Tu config real (ignorada por git, contiene hosts/usuarios reales)
├── restore-pg-backup.sh       # Script para restaurar una base de datos PostgreSQL
├── create-pg-backup.sh        # Script para crear un respaldo de PostgreSQL
└── README.md                  # Este archivo
```

> 📌 **Nota:** El directorio de respaldos (`Dump_Files/` por defecto, o el que definas en `DUMP_FOLDER_NAME` para cada entorno) se creará automáticamente la primera vez que ejecutes un script.

---

## ⚙️ Configuración

Todos los datos de conexión viven en un único archivo **`environments.json`**, en el mismo directorio que los scripts. **No** se sube a git — solo se sube `environments.json.example`, para que el repositorio nunca lleve hosts, usuarios ni nombres de base de datos reales.

### **Paso 1: Crea tu `environments.json` a partir del ejemplo**

```bash
cp environments.json.example environments.json
```

Después edita `environments.json`:

* Quita los comentarios `//` y los placeholders `...` del ejemplo — están solo para explicar cada campo y no son JSON válido.
* Renombra las claves de primer nivel (`localHost`, `biolanglobal_dev`, ...) por los nombres que quieras ver en el menú de selección — un objeto por proyecto/entorno.
* Rellena los valores reales de cada campo. Comprueba que el resultado sea JSON válido (llaves emparejadas, comas entre campos, sin coma sobrante antes de un `}` de cierre).

Campos soportados por entorno:

| Campo | Obligatorio | Descripción |
|---|---|---|
| `DB_HOST` | No (por defecto: `localhost`) | Host del servidor de la base de datos. |
| `DB_PORT` | No (por defecto: `5432`) | Puerto de PostgreSQL. |
| `DB_USERNAME` | No (por defecto: `postgres`) | Usuario para la conexión. |
| `DUMP_FOLDER_NAME` | No (por defecto: `Dump_Files`) | Carpeta donde se guardan/leen los dumps de este entorno. |
| `DB_NAME` | No | Nombre de la base de datos. Si lo defines, los scripts lo usan directamente y se saltan la pregunta del nombre. Déjalo como `null` (u omítelo) para que se pregunte siempre — muy útil en una entrada `localhost` que reutilizas para varias bases de datos. |
| `ALLOW_RESTORE` | No (por defecto: `true`) | Ponlo en `false` para ocultar este entorno del menú de `restore-pg-backup.sh`. Úsalo en entornos de producción que no quieras sobrescribir por error. No afecta a `create-pg-backup.sh`. |

La contraseña de la base de datos **nunca** se guarda en `environments.json` — ambos scripts siempre la piden de forma interactiva (o la leen de tu `~/.pgpass`), que es como las herramientas cliente de PostgreSQL gestionan normalmente las credenciales.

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

* Si `environments.json` define más de un entorno, muestra un menú numerado para elegir; si solo hay uno, se usa automáticamente.
* Solicita el nombre de la base de datos de origen — salvo que `DB_NAME` ya esté definido para el entorno elegido.
* Comprueba que la versión de tu `pg_dump` local es compatible con la del servidor, y elige automáticamente el binario versionado correcto si tienes varias versiones del cliente instaladas.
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

1. **Selección de entorno:** Mismo menú que arriba, pero solo muestra los entornos donde `ALLOW_RESTORE` no sea `false`.
2. **Selección del respaldo:** Lista los archivos disponibles en la carpeta de dumps de ese entorno usando `fzf`.
3. **Base de datos destino:** Solicita el nombre de la base de datos destino — salvo que `DB_NAME` ya esté definido para el entorno elegido.
4. **Eliminar y recrear:** Elimina la base de datos destino (si existe) y la crea nuevamente.
5. **Restauración:** Carga el respaldo seleccionado en la base de datos destino.
