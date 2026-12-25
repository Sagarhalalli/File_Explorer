# File Explorer (Flutter + Local REST Backend)

A cross-platform **Flutter File Explorer** backed by a lightweight, zero-dependency **Python local filesystem REST API**.

## Features

- **Real local filesystem browsing** via `backend/server.py` (uses Python stdlib only — no `pip install` needed).
- **Search**: debounced search in the current folder or recursively across subfolders.
- **Filtering**: filter by category (`Folders`, `Files`, `Images`, `Documents`, `Code`, `Media`, `Archives`, `Other`), file extension (e.g., `.pdf`), and toggle hidden files.
- **Sorting**: sort by `Name`, `Date Modified`, `Size`, or `Type` (ascending/descending) with optional *Folders first*.
- **Full CRUD**: create folders, create text files (with optional initial content), rename, move (single or batch via interactive folder picker), and delete (single or batch with confirmation).
- **Responsive Material 3 UI**: adaptive desktop sidebar + mobile drawer, clickable breadcrumb bar with inline path editing, List & Grid views, and Light/Dark theme toggle.
- **Safe by default**: backend binds to `127.0.0.1` only, restricts access inside `--root` (prevents `..` / symlink escapes), validates filenames (including Windows reserved names), blocks moving a folder into itself, and prevents deleting the root directory.

## Project Structure

```text
file_explorer/
├── backend/
│   ├── server.py            # Local filesystem REST API (Python stdlib)
│   └── test_server.py       # Integration tests for all endpoints
├── lib/
│   ├── main.dart
│   ├── data/
│   │   ├── repositories/
│   │   └── services/
│   ├── domain/
│   │   └── models/
│   └── ui/
│       ├── core/
│       └── features/explorer/
├── test/                    # Flutter/Dart unit tests
├── pubspec.yaml
└── start_backend.ps1        # Windows helper to launch the API server
```

## 1. Run the Local Backend API

```powershell
# Recommended (no PowerShell execution-policy prompt needed):
.\start_backend.bat

# Or run Python directly:
python backend\server.py

# Or run the PowerShell launcher if script execution is restricted:
powershell -ExecutionPolicy Bypass -File .\start_backend.ps1

# Custom root directory and port:
python backend\server.py --root "C:\Users\YourName\Documents" --port 8765

# Optional: allow browsing all local drives:
python backend\server.py --allow-all-drives

# Optional: require a bearer token:
python backend\server.py --token "your-secret-token"
```

Run backend tests:

```powershell
python -m unittest discover -s backend -p "test_*.py" -v
```

## 2. Run the Flutter App

> Requires the Flutter SDK (>= 3.22). Generate platform runner folders (`windows/`, `macos/`, `linux/`, `web/`, etc.) once from this project root.

```powershell
cd path\to\file_explorer
flutter create . --project-name file_explorer
flutter pub get
flutter test
flutter run -d edge
```

You can also target another backend URL at build/run time:

```powershell
flutter run -d windows --dart-define=EXPLORER_API_URL=http://127.0.0.1:8765
```

Or update the server URL and optional bearer token inside the app using the **Backend API Settings** button at the bottom of the left sidebar.

## REST API Endpoints

| Method | Path | Description |
| :--- | :--- | :--- |
| `GET` | `/api/health` | Health check, API version, active root path, OS platform, disk usage |
| `GET` | `/api/roots` | Shortcut locations (Root, Home, Desktop, Documents, etc.) with disk usage |
| `GET` | `/api/list` | List directory (`path`, `search`, `type`, `extension`, `include_hidden`, `sort_by`, `order`, `folders_first`, `recursive`) |
| `GET` | `/api/info` | Single file/folder metadata including folder recursive item/size summary |
| `GET` | `/api/preview` | Safe UTF-8 text/code preview (64 KB cap) or image/binary metadata |
| `GET` | `/api/raw` | Stream raw file bytes (`download=true` forces attachment) |
| `GET` | `/api/tree` | Directory tree (`path`, `depth`) |
| `POST` | `/api/mkdir` | Create folder (`parent`, `name`) |
| `POST` | `/api/file` | Create file (`parent`, `name`, `content`) |
| `POST` | `/api/copy` | Copy or duplicate entries with auto-naming (`sources`, optional `destination`) |
| `PATCH` | `/api/rename` | Rename file/folder (`path`, `newName`) |
| `POST` | `/api/move` | Move one or more entries (`sources`, `destination`) |
| `DELETE` | `/api/delete` | Delete one or more entries (`paths`, `recursive`) |
