#!/usr/bin/env python3
"""Local filesystem REST API backend for the Flutter File Explorer app.

Uses only the Python standard library (zero external dependencies).
Binds to 127.0.0.1 by default and enforces strict path containment within
a configurable root directory.
"""

from __future__ import annotations

import argparse
import hmac
import json
import mimetypes
import os
import platform
import shutil
import string
import sys
import traceback
from datetime import datetime, timezone
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlparse

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 8765
MAX_SEARCH_RESULTS = 1000
MAX_REQUEST_BODY_BYTES = 1024 * 1024  # 1 MiB
MAX_PREVIEW_BYTES = 64 * 1024  # 64 KiB text preview cap
MAX_RAW_INLINE_BYTES = 25 * 1024 * 1024  # 25 MiB inline preview cap
MAX_INFO_SCAN_ENTRIES = 2000  # Cap folder summary scan for responsiveness

WINDOWS_RESERVED_NAMES = {
    "CON",
    "PRN",
    "AUX",
    "NUL",
    *(f"COM{i}" for i in range(1, 10)),
    *(f"LPT{i}" for i in range(1, 10)),
}
INVALID_FILENAME_CHARS = set('<>:"/\\|?*')

CATEGORY_EXTENSIONS: dict[str, set[str]] = {
    "images": {
        ".png",
        ".jpg",
        ".jpeg",
        ".gif",
        ".webp",
        ".bmp",
        ".svg",
        ".ico",
        ".tiff",
        ".heic",
    },
    "documents": {
        ".pdf",
        ".doc",
        ".docx",
        ".xls",
        ".xlsx",
        ".ppt",
        ".pptx",
        ".odt",
        ".ods",
        ".txt",
        ".md",
        ".rtf",
        ".csv",
        ".epub",
    },
    "code": {
        ".dart",
        ".py",
        ".js",
        ".ts",
        ".tsx",
        ".jsx",
        ".json",
        ".yaml",
        ".yml",
        ".toml",
        ".xml",
        ".html",
        ".css",
        ".scss",
        ".sql",
        ".sh",
        ".ps1",
        ".c",
        ".cpp",
        ".h",
        ".hpp",
        ".java",
        ".kt",
        ".rs",
        ".go",
        ".rb",
        ".php",
        ".swift",
    },
    "media": {
        ".mp3",
        ".wav",
        ".flac",
        ".aac",
        ".ogg",
        ".m4a",
        ".mp4",
        ".mkv",
        ".avi",
        ".mov",
        ".webm",
        ".wmv",
    },
    "archives": {
        ".zip",
        ".tar",
        ".gz",
        ".bz2",
        ".xz",
        ".7z",
        ".rar",
        ".tgz",
    },
}


class ApiError(Exception):
    """Structured HTTP error returned as JSON."""

    def __init__(self, status: HTTPStatus, message: str, code: str = "error") -> None:
        super().__init__(message)
        self.status = status
        self.message = message
        self.code = code


def validate_entry_name(raw_name: Any) -> str:
    """Validate a single file or folder name (no path traversal or invalid chars)."""
    if not isinstance(raw_name, str):
        raise ApiError(HTTPStatus.BAD_REQUEST, "Name must be a string.", "invalid_name")

    name = raw_name.strip()
    if not name or name in {".", ".."}:
        raise ApiError(
            HTTPStatus.BAD_REQUEST,
            "Name cannot be empty, '.', or '..'.",
            "invalid_name",
        )
    if any(ch in INVALID_FILENAME_CHARS or ord(ch) < 32 for ch in name):
        raise ApiError(
            HTTPStatus.BAD_REQUEST,
            'Name contains invalid characters (<>:"/\\|?* or control chars).',
            "invalid_name",
        )
    if name.endswith(" ") or name.endswith("."):
        raise ApiError(
            HTTPStatus.BAD_REQUEST,
            "Name cannot end with a space or period.",
            "invalid_name",
        )
    stem = name.split(".", 1)[0].upper()
    if os.name == "nt" and stem in WINDOWS_RESERVED_NAMES:
        raise ApiError(
            HTTPStatus.BAD_REQUEST,
            f"'{name}' is a reserved filename on Windows.",
            "invalid_name",
        )
    return name


def classify_category(is_dir: bool, extension: str) -> str:
    if is_dir:
        return "folder"
    ext = extension.lower()
    for category, extensions in CATEGORY_EXTENSIONS.items():
        if ext in extensions:
            return category
    return "other"


def is_hidden_path(path: Path) -> bool:
    if path.name.startswith("."):
        return True
    if os.name == "nt":
        try:
            attrs = getattr(os.stat(path, follow_symlinks=False), "st_file_attributes", 0)
            return bool(attrs & 0x2)  # FILE_ATTRIBUTE_HIDDEN
        except OSError:
            return False
    return False


def format_timestamp(ts: float) -> str:
    return datetime.fromtimestamp(ts, tz=timezone.utc).isoformat()


def serialize_entry(path: Path, root: Path, include_child_count: bool = False) -> dict[str, Any]:
    stat = path.lstat()
    is_symlink = path.is_symlink()
    is_dir = path.is_dir()
    ext = "" if is_dir else path.suffix.lower()
    mime_type = None if is_dir else mimetypes.guess_type(path.name)[0]
    parent_path = str(path.parent) if path != root else str(root)
    rel_path = "" if path == root else str(path.relative_to(root))

    data: dict[str, Any] = {
        "name": path.name or str(path),
        "path": str(path),
        "relativePath": rel_path.replace("\\", "/"),
        "parentPath": parent_path,
        "isDirectory": is_dir,
        "isSymlink": is_symlink,
        "isHidden": is_hidden_path(path),
        "size": 0 if is_dir else stat.st_size,
        "modifiedAt": format_timestamp(stat.st_mtime),
        "createdAt": format_timestamp(stat.st_ctime),
        "extension": ext,
        "category": classify_category(is_dir, ext),
        "mimeType": mime_type,
    }
    if include_child_count and is_dir:
        try:
            data["childCount"] = sum(1 for _ in os.scandir(path))
        except OSError:
            data["childCount"] = None
    return data


def _matches_filter(
    entry: dict[str, Any],
    *,
    search: str,
    entry_type: str,
    extension_filter: str,
    include_hidden: bool,
) -> bool:
    if not include_hidden and entry["isHidden"]:
        return False

    if search and search not in entry["name"].lower():
        return False

    is_dir = bool(entry["isDirectory"])
    if entry_type == "folders" and not is_dir:
        return False
    if entry_type == "files" and is_dir:
        return False
    if entry_type in CATEGORY_EXTENSIONS and entry["category"] != entry_type:
        return False
    if entry_type == "other" and entry["category"] != "other":
        return False

    if extension_filter:
        normalized_ext = (
            extension_filter.lower()
            if extension_filter.startswith(".")
            else f".{extension_filter.lower()}"
        )
        if is_dir or entry["extension"].lower() != normalized_ext:
            return False

    return True


def _sort_entries(
    entries: list[dict[str, Any]],
    *,
    sort_by: str,
    order: str,
    folders_first: bool,
) -> list[dict[str, Any]]:
    reverse = order == "desc"

    def key_fn(item: dict[str, Any]) -> Any:
        if sort_by == "size":
            return int(item["size"])
        if sort_by == "modified":
            return item["modifiedAt"]
        if sort_by == "type":
            return (item["category"], item["extension"], item["name"].lower())
        return item["name"].lower()

    if folders_first:
        folders = [e for e in entries if e["isDirectory"]]
        files = [e for e in entries if not e["isDirectory"]]
        folders.sort(key=key_fn, reverse=reverse)
        files.sort(key=key_fn, reverse=reverse)
        return folders + files

    return sorted(entries, key=key_fn, reverse=reverse)


def _safe_disk_usage(path: Path) -> dict[str, int] | None:
    try:
        usage = shutil.disk_usage(path)
        return {
            "total": usage.total,
            "used": usage.used,
            "free": usage.free,
        }
    except OSError:
        return None


def _unique_copy_target(destination: Path, source_name: str, is_dir: bool) -> Path:
    """Return a non-colliding copy target path (e.g. 'notes - Copy.txt')."""
    candidate = destination / source_name
    if not candidate.exists():
        return candidate

    if is_dir:
        stem, suffix = source_name, ""
    else:
        p = Path(source_name)
        stem, suffix = p.stem, p.suffix

    index = 1
    while True:
        label = "Copy" if index == 1 else f"Copy ({index})"
        alt = destination / f"{stem} - {label}{suffix}"
        if not alt.exists():
            return alt
        index += 1


def _is_within_root(target: Path, root: Path) -> bool:
    try:
        target.relative_to(root)
        return True
    except ValueError:
        return False


class FileExplorerBackend:
    """Safe, sandboxed local filesystem operations service."""

    def __init__(
        self,
        root: Path,
        *,
        allow_all_drives: bool = False,
        auth_token: str | None = None,
    ) -> None:
        self.root = root.expanduser().resolve()
        if not self.root.exists() or not self.root.is_dir():
            raise ValueError(f"Root directory does not exist or is not a directory: {self.root}")
        self.allow_all_drives = allow_all_drives
        self.auth_token = auth_token

    def resolve_path(self, raw_path: str | None, *, must_exist: bool = True) -> Path:
        if raw_path is None or not str(raw_path).strip():
            return self.root

        candidate = Path(str(raw_path)).expanduser()
        if not candidate.is_absolute():
            candidate = self.root / candidate

        try:
            resolved = candidate.resolve(strict=must_exist)
        except FileNotFoundError as exc:
            raise ApiError(
                HTTPStatus.NOT_FOUND,
                f"Path does not exist: {raw_path}",
                "not_found",
            ) from exc
        except OSError as exc:
            raise ApiError(
                HTTPStatus.BAD_REQUEST,
                f"Invalid path: {raw_path} ({exc})",
                "invalid_path",
            ) from exc

        if not self.allow_all_drives and not _is_within_root(resolved, self.root):
            raise ApiError(
                HTTPStatus.FORBIDDEN,
                "Access outside the configured root directory is not allowed.",
                "outside_root",
            )

        if must_exist and not resolved.exists():
            raise ApiError(
                HTTPStatus.NOT_FOUND,
                f"Path does not exist: {raw_path}",
                "not_found",
            )
        return resolved

    def _safe_root_for(self, path: Path) -> Path:
        if _is_within_root(path, self.root):
            return self.root
        return Path(path.anchor) if path.anchor else self.root

    def health(self) -> dict[str, Any]:
        return {
            "status": "ok",
            "version": "2.0.0",
            "root": str(self.root),
            "platform": platform.system(),
            "allowAllDrives": self.allow_all_drives,
            "authRequired": bool(self.auth_token),
            "disk": _safe_disk_usage(self.root),
        }

    def list_roots(self) -> list[dict[str, Any]]:
        locations: list[dict[str, Any]] = [
            {
                "label": "Root",
                "path": str(self.root),
                "kind": "root",
                "disk": _safe_disk_usage(self.root),
            }
        ]
        seen = {str(self.root).lower()}

        home = Path.home().resolve()
        candidates = [
            ("Home", home, "home"),
            ("Desktop", home / "Desktop", "desktop"),
            ("Documents", home / "Documents", "documents"),
            ("Downloads", home / "Downloads", "downloads"),
            ("Pictures", home / "Pictures", "pictures"),
        ]
        for label, cand, kind in candidates:
            if not cand.exists() or not cand.is_dir():
                continue
            if not self.allow_all_drives and not _is_within_root(cand, self.root):
                continue
            key = str(cand).lower()
            if key in seen:
                continue
            seen.add(key)
            locations.append(
                {
                    "label": label,
                    "path": str(cand),
                    "kind": kind,
                    "disk": _safe_disk_usage(cand),
                }
            )

        if self.allow_all_drives and os.name == "nt":
            for letter in string.ascii_uppercase:
                drive = Path(f"{letter}:\\")
                if drive.exists():
                    key = str(drive).lower()
                    if key not in seen:
                        seen.add(key)
                        locations.append(
                            {
                                "label": f"Drive {letter}:",
                                "path": str(drive),
                                "kind": "drive",
                                "disk": _safe_disk_usage(drive),
                            }
                        )
        elif self.allow_all_drives:
            fs_root = Path("/")
            if str(fs_root).lower() not in seen:
                locations.append(
                    {
                        "label": "System Root",
                        "path": "/",
                        "kind": "drive",
                        "disk": _safe_disk_usage(fs_root),
                    }
                )

        return locations

    def list_directory(
        self,
        raw_path: str | None,
        *,
        search: str = "",
        entry_type: str = "all",
        extension_filter: str = "",
        include_hidden: bool = False,
        sort_by: str = "name",
        order: str = "asc",
        folders_first: bool = True,
        recursive: bool = False,
    ) -> dict[str, Any]:
        directory = self.resolve_path(raw_path, must_exist=True)
        if not directory.is_dir():
            raise ApiError(
                HTTPStatus.BAD_REQUEST,
                f"Path is not a directory: {directory}",
                "not_directory",
            )

        base_root = self._safe_root_for(directory)
        normalized_search = search.strip().lower()
        normalized_type = entry_type.strip().lower() or "all"
        normalized_sort = sort_by.strip().lower() or "name"
        normalized_order = "desc" if order.strip().lower() == "desc" else "asc"

        if normalized_sort not in {"name", "size", "modified", "type"}:
            raise ApiError(
                HTTPStatus.BAD_REQUEST,
                "Invalid sort_by value. Use name, size, modified, or type.",
                "invalid_sort",
            )

        entries: list[dict[str, Any]] = []
        truncated = False
        total_before_filter = 0

        try:
            if recursive:
                for dirpath, dirnames, filenames in os.walk(directory, followlinks=False):
                    current_dir = Path(dirpath)
                    if not include_hidden:
                        dirnames[:] = [d for d in dirnames if not is_hidden_path(current_dir / d)]
                    for name in (*dirnames, *filenames):
                        item_path = current_dir / name
                        total_before_filter += 1
                        try:
                            serialized = serialize_entry(item_path, base_root)
                        except OSError:
                            continue
                        if _matches_filter(
                            serialized,
                            search=normalized_search,
                            entry_type=normalized_type,
                            extension_filter=extension_filter,
                            include_hidden=include_hidden,
                        ):
                            entries.append(serialized)
                            if len(entries) >= MAX_SEARCH_RESULTS:
                                truncated = True
                                break
                    if truncated:
                        break
            else:
                with os.scandir(directory) as scanner:
                    for dir_entry in scanner:
                        item_path = Path(dir_entry.path)
                        total_before_filter += 1
                        try:
                            serialized = serialize_entry(item_path, base_root)
                        except OSError:
                            continue
                        if _matches_filter(
                            serialized,
                            search=normalized_search,
                            entry_type=normalized_type,
                            extension_filter=extension_filter,
                            include_hidden=include_hidden,
                        ):
                            entries.append(serialized)
        except PermissionError as exc:
            raise ApiError(
                HTTPStatus.FORBIDDEN,
                f"Permission denied reading directory: {directory}",
                "permission_denied",
            ) from exc

        sorted_entries = _sort_entries(
            entries,
            sort_by=normalized_sort,
            order=normalized_order,
            folders_first=folders_first,
        )

        parent_path: str | None
        if directory == base_root or directory.parent == directory:
            parent_path = None
        else:
            parent_path = str(directory.parent)

        # Build structured breadcrumb segments
        breadcrumbs: list[dict[str, str]] = []
        if _is_within_root(directory, base_root):
            breadcrumbs.append({"label": base_root.name or str(base_root), "path": str(base_root)})
            if directory != base_root:
                rel_parts = directory.relative_to(base_root).parts
                running = base_root
                for part in rel_parts:
                    running = running / part
                    breadcrumbs.append({"label": part, "path": str(running)})

        return {
            "currentPath": str(directory),
            "parentPath": parent_path,
            "rootPath": str(base_root),
            "breadcrumbs": breadcrumbs,
            "entries": sorted_entries,
            "totalCount": len(sorted_entries),
            "unfilteredCount": total_before_filter,
            "truncated": truncated,
            "recursive": recursive,
        }

    def get_info(self, raw_path: str) -> dict[str, Any]:
        target = self.resolve_path(raw_path, must_exist=True)
        info = serialize_entry(target, self._safe_root_for(target), include_child_count=True)
        if target.is_dir():
            folder_count = 0
            file_count = 0
            total_bytes = 0
            scanned = 0
            truncated = False
            try:
                for dirpath, dirnames, filenames in os.walk(target, followlinks=False):
                    for _ in dirnames:
                        folder_count += 1
                        scanned += 1
                        if scanned >= MAX_INFO_SCAN_ENTRIES:
                            truncated = True
                            break
                    if truncated:
                        break
                    for fname in filenames:
                        file_count += 1
                        scanned += 1
                        try:
                            total_bytes += (Path(dirpath) / fname).lstat().st_size
                        except OSError:
                            pass
                        if scanned >= MAX_INFO_SCAN_ENTRIES:
                            truncated = True
                            break
                    if truncated:
                        break
            except OSError:
                pass
            info["folderCount"] = folder_count
            info["fileCount"] = file_count
            info["totalSize"] = total_bytes
            info["sizeTruncated"] = truncated
        return info

    def preview_file(self, raw_path: str) -> dict[str, Any]:
        target = self.resolve_path(raw_path, must_exist=True)
        if not target.is_file():
            raise ApiError(HTTPStatus.BAD_REQUEST, "Preview is only available for files.", "not_file")

        stat = target.lstat()
        ext = target.suffix.lower()
        category = classify_category(False, ext)
        mime_type = mimetypes.guess_type(target.name)[0] or "application/octet-stream"

        if category == "images":
            return {
                "path": str(target),
                "name": target.name,
                "kind": "image",
                "mimeType": mime_type,
                "size": stat.st_size,
                "isBinary": True,
                "content": None,
                "truncated": False,
                "lineCount": 0,
            }

        try:
            with target.open("rb") as handle:
                chunk = handle.read(MAX_PREVIEW_BYTES + 1)
        except PermissionError as exc:
            raise ApiError(HTTPStatus.FORBIDDEN, "Permission denied reading file.", "permission_denied") from exc
        except OSError as exc:
            raise ApiError(HTTPStatus.INTERNAL_SERVER_ERROR, f"Failed to read file: {exc}", "read_failed") from exc

        truncated = len(chunk) > MAX_PREVIEW_BYTES or stat.st_size > MAX_PREVIEW_BYTES
        sample = chunk[:MAX_PREVIEW_BYTES]
        is_binary = b"\x00" in sample
        if is_binary:
            return {
                "path": str(target),
                "name": target.name,
                "kind": "binary",
                "mimeType": mime_type,
                "size": stat.st_size,
                "isBinary": True,
                "content": None,
                "truncated": truncated,
                "lineCount": 0,
            }

        text = sample.decode("utf-8", errors="replace")
        return {
            "path": str(target),
            "name": target.name,
            "kind": "text",
            "mimeType": mime_type,
            "size": stat.st_size,
            "isBinary": False,
            "content": text,
            "truncated": truncated,
            "lineCount": text.count("\n") + (1 if text else 0),
        }

    def read_raw_file(self, raw_path: str) -> tuple[bytes, str, str]:
        target = self.resolve_path(raw_path, must_exist=True)
        if not target.is_file():
            raise ApiError(HTTPStatus.BAD_REQUEST, "Path is not a file.", "not_file")
        stat = target.lstat()
        if stat.st_size > MAX_RAW_INLINE_BYTES:
            raise ApiError(
                HTTPStatus.REQUEST_ENTITY_TOO_LARGE,
                "File exceeds inline preview limit (25 MB).",
                "file_too_large",
            )
        mime_type = mimetypes.guess_type(target.name)[0] or "application/octet-stream"
        try:
            data = target.read_bytes()
        except PermissionError as exc:
            raise ApiError(HTTPStatus.FORBIDDEN, "Permission denied reading file.", "permission_denied") from exc
        return data, mime_type, target.name

    def copy_entries(
        self,
        raw_sources: list[str],
        raw_destination: str | None = None,
    ) -> list[dict[str, Any]]:
        if not raw_sources:
            raise ApiError(HTTPStatus.BAD_REQUEST, "At least one source path is required.", "invalid_sources")

        explicit_dest = (
            self.resolve_path(raw_destination, must_exist=True)
            if raw_destination and raw_destination.strip()
            else None
        )
        if explicit_dest is not None and not explicit_dest.is_dir():
            raise ApiError(
                HTTPStatus.BAD_REQUEST,
                "Destination path must be an existing directory.",
                "not_directory",
            )

        copied: list[dict[str, Any]] = []
        for raw_src in raw_sources:
            src = self.resolve_path(raw_src, must_exist=True)
            if src == self.root:
                raise ApiError(HTTPStatus.FORBIDDEN, "Cannot copy the root directory.", "cannot_copy_root")
            destination = explicit_dest if explicit_dest is not None else src.parent
            if src.is_dir() and _is_within_root(destination, src) and destination != src:
                raise ApiError(
                    HTTPStatus.BAD_REQUEST,
                    f"Cannot copy folder '{src.name}' into its own subfolder.",
                    "invalid_copy",
                )
            target = _unique_copy_target(destination, src.name, src.is_dir())
            if not self.allow_all_drives and not _is_within_root(target.resolve(strict=False), self.root):
                raise ApiError(HTTPStatus.FORBIDDEN, "Target escapes root directory.", "outside_root")
            try:
                if src.is_dir():
                    shutil.copytree(src, target, symlinks=True)
                else:
                    shutil.copy2(src, target)
            except PermissionError as exc:
                raise ApiError(
                    HTTPStatus.FORBIDDEN,
                    f"Permission denied copying '{src.name}'.",
                    "permission_denied",
                ) from exc
            except OSError as exc:
                raise ApiError(
                    HTTPStatus.INTERNAL_SERVER_ERROR,
                    f"Failed to copy '{src.name}': {exc}",
                    "copy_failed",
                ) from exc
            copied.append(serialize_entry(target, self._safe_root_for(target)))

        return copied

    def get_tree(self, raw_path: str | None, *, depth: int = 1) -> dict[str, Any]:
        target = self.resolve_path(raw_path, must_exist=True)
        if not target.is_dir():
            raise ApiError(HTTPStatus.BAD_REQUEST, "Path is not a directory.", "not_directory")

        bounded_depth = max(0, min(depth, 4))

        def build_node(node_path: Path, remaining: int) -> dict[str, Any]:
            children: list[dict[str, Any]] = []
            if remaining > 0:
                try:
                    subfolders = sorted(
                        (
                            Path(e.path)
                            for e in os.scandir(node_path)
                            if e.is_dir(follow_symlinks=False) and not is_hidden_path(Path(e.path))
                        ),
                        key=lambda p: p.name.lower(),
                    )
                    children = [build_node(sub, remaining - 1) for sub in subfolders[:200]]
                except OSError:
                    children = []
            return {
                "name": node_path.name or str(node_path),
                "path": str(node_path),
                "children": children,
            }

        return build_node(target, bounded_depth)

    def create_directory(self, raw_parent: str | None, raw_name: Any) -> dict[str, Any]:
        parent = self.resolve_path(raw_parent, must_exist=True)
        if not parent.is_dir():
            raise ApiError(HTTPStatus.BAD_REQUEST, "Parent path is not a directory.", "not_directory")
        name = validate_entry_name(raw_name)
        target = parent / name
        if not self.allow_all_drives and not _is_within_root(target.resolve(strict=False), self.root):
            raise ApiError(HTTPStatus.FORBIDDEN, "Target escapes root directory.", "outside_root")
        if target.exists():
            raise ApiError(HTTPStatus.CONFLICT, f"'{name}' already exists.", "already_exists")
        try:
            target.mkdir(parents=False, exist_ok=False)
        except PermissionError as exc:
            raise ApiError(HTTPStatus.FORBIDDEN, "Permission denied creating folder.", "permission_denied") from exc
        return serialize_entry(target, self._safe_root_for(target))

    def create_file(
        self,
        raw_parent: str | None,
        raw_name: Any,
        content: str = "",
    ) -> dict[str, Any]:
        parent = self.resolve_path(raw_parent, must_exist=True)
        if not parent.is_dir():
            raise ApiError(HTTPStatus.BAD_REQUEST, "Parent path is not a directory.", "not_directory")
        name = validate_entry_name(raw_name)
        target = parent / name
        if not self.allow_all_drives and not _is_within_root(target.resolve(strict=False), self.root):
            raise ApiError(HTTPStatus.FORBIDDEN, "Target escapes root directory.", "outside_root")
        if target.exists():
            raise ApiError(HTTPStatus.CONFLICT, f"'{name}' already exists.", "already_exists")
        if not isinstance(content, str):
            raise ApiError(HTTPStatus.BAD_REQUEST, "File content must be a string.", "invalid_content")
        try:
            target.write_text(content, encoding="utf-8")
        except PermissionError as exc:
            raise ApiError(HTTPStatus.FORBIDDEN, "Permission denied creating file.", "permission_denied") from exc
        return serialize_entry(target, self._safe_root_for(target))

    def rename_entry(self, raw_path: str, raw_new_name: Any) -> dict[str, Any]:
        source = self.resolve_path(raw_path, must_exist=True)
        if source == self.root:
            raise ApiError(HTTPStatus.FORBIDDEN, "Cannot rename the root directory.", "cannot_rename_root")
        new_name = validate_entry_name(raw_new_name)
        target = source.parent / new_name
        if not self.allow_all_drives and not _is_within_root(target.resolve(strict=False), self.root):
            raise ApiError(HTTPStatus.FORBIDDEN, "Target escapes root directory.", "outside_root")

        # Allow case-only renames on case-insensitive filesystems (e.g., Windows).
        same_entry_case_change = source.name.lower() == new_name.lower() and source.name != new_name
        if target.exists() and not same_entry_case_change:
            raise ApiError(HTTPStatus.CONFLICT, f"'{new_name}' already exists.", "already_exists")
        if source.name == new_name:
            return serialize_entry(source, self._safe_root_for(source))

        try:
            if same_entry_case_change:
                temp_path = source.parent / f".__rename_tmp_{os.getpid()}_{new_name}"
                source.rename(temp_path)
                temp_path.rename(target)
            else:
                source.rename(target)
        except PermissionError as exc:
            raise ApiError(HTTPStatus.FORBIDDEN, "Permission denied renaming item.", "permission_denied") from exc
        except OSError as exc:
            raise ApiError(HTTPStatus.INTERNAL_SERVER_ERROR, f"Failed to rename: {exc}", "rename_failed") from exc

        return serialize_entry(target, self._safe_root_for(target))

    def move_entries(self, raw_sources: list[str], raw_destination: str) -> list[dict[str, Any]]:
        if not raw_sources:
            raise ApiError(HTTPStatus.BAD_REQUEST, "At least one source path is required.", "invalid_sources")

        destination = self.resolve_path(raw_destination, must_exist=True)
        if not destination.is_dir():
            raise ApiError(
                HTTPStatus.BAD_REQUEST,
                "Destination path must be an existing directory.",
                "not_directory",
            )

        sources: list[Path] = []
        for raw_src in raw_sources:
            src = self.resolve_path(raw_src, must_exist=True)
            if src == self.root:
                raise ApiError(HTTPStatus.FORBIDDEN, "Cannot move the root directory.", "cannot_move_root")
            if src == destination:
                raise ApiError(HTTPStatus.BAD_REQUEST, f"Cannot move '{src.name}' into itself.", "invalid_move")
            if src.is_dir() and _is_within_root(destination, src):
                raise ApiError(
                    HTTPStatus.BAD_REQUEST,
                    f"Cannot move folder '{src.name}' into its own subfolder.",
                    "invalid_move",
                )
            target = destination / src.name
            if target.exists() and target.resolve() != src.resolve():
                raise ApiError(
                    HTTPStatus.CONFLICT,
                    f"Destination already contains '{src.name}'.",
                    "already_exists",
                )
            sources.append(src)

        moved: list[dict[str, Any]] = []
        for src in sources:
            target = destination / src.name
            if src.parent.resolve() == destination.resolve():
                moved.append(serialize_entry(src, self._safe_root_for(src)))
                continue
            try:
                final_path = Path(shutil.move(str(src), str(target)))
            except PermissionError as exc:
                raise ApiError(
                    HTTPStatus.FORBIDDEN,
                    f"Permission denied moving '{src.name}'.",
                    "permission_denied",
                ) from exc
            except OSError as exc:
                raise ApiError(
                    HTTPStatus.INTERNAL_SERVER_ERROR,
                    f"Failed to move '{src.name}': {exc}",
                    "move_failed",
                ) from exc
            moved.append(serialize_entry(final_path, self._safe_root_for(final_path)))

        return moved

    def delete_entries(self, raw_paths: list[str], *, recursive: bool = True) -> dict[str, Any]:
        if not raw_paths:
            raise ApiError(HTTPStatus.BAD_REQUEST, "At least one path is required.", "invalid_paths")

        targets = [self.resolve_path(p, must_exist=True) for p in raw_paths]
        for target in targets:
            if target == self.root:
                raise ApiError(
                    HTTPStatus.FORBIDDEN,
                    "Cannot delete the root directory.",
                    "cannot_delete_root",
                )

        deleted: list[str] = []
        for target in targets:
            try:
                if target.is_dir() and not target.is_symlink():
                    if recursive:
                        shutil.rmtree(target)
                    else:
                        target.rmdir()
                else:
                    target.unlink()
                deleted.append(str(target))
            except PermissionError as exc:
                raise ApiError(
                    HTTPStatus.FORBIDDEN,
                    f"Permission denied deleting '{target.name}'.",
                    "permission_denied",
                ) from exc
            except OSError as exc:
                raise ApiError(
                    HTTPStatus.INTERNAL_SERVER_ERROR,
                    f"Failed to delete '{target.name}': {exc}",
                    "delete_failed",
                ) from exc

        return {"deleted": deleted, "count": len(deleted)}


def _is_localhost_origin(origin: str) -> bool:
    if not origin:
        return False
    parsed = urlparse(origin)
    return parsed.hostname in {"localhost", "127.0.0.1", "::1"} and parsed.scheme in {"http", "https"}


def make_handler(backend: FileExplorerBackend) -> type[BaseHTTPRequestHandler]:
    """Create an HTTP request handler bound to the given backend instance."""

    class ExplorerRequestHandler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
            sys.stderr.write(f"[explorer-api] {self.address_string()} - {format % args}\n")

        def _apply_cors_headers(self) -> None:
            origin = self.headers.get("Origin", "")
            if _is_localhost_origin(origin):
                self.send_header("Access-Control-Allow-Origin", origin)
                self.send_header("Vary", "Origin")
            elif not origin:
                # Non-browser native clients (desktop/mobile) do not send Origin.
                pass
            self.send_header("Access-Control-Allow-Methods", "GET, POST, PATCH, PUT, DELETE, OPTIONS")
            self.send_header(
                "Access-Control-Allow-Headers",
                "Content-Type, Authorization, X-Explorer-Token, Accept",
            )
            self.send_header("Access-Control-Max-Age", "600")

        def _send_json(self, status: HTTPStatus | int, payload: dict[str, Any]) -> None:
            body = json.dumps(payload).encode("utf-8")
            self.send_response(int(status))
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self._apply_cors_headers()
            self.end_headers()
            self.wfile.write(body)

        def _send_bytes(
            self,
            status: HTTPStatus | int,
            data: bytes,
            *,
            content_type: str,
            filename: str | None = None,
            as_attachment: bool = False,
        ) -> None:
            self.send_response(int(status))
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Cache-Control", "no-store")
            if filename:
                disposition = "attachment" if as_attachment else "inline"
                safe_name = filename.replace('"', "").replace("\r", "").replace("\n", "")
                self.send_header("Content-Disposition", f'{disposition}; filename="{safe_name}"')
            self._apply_cors_headers()
            self.end_headers()
            self.wfile.write(data)

        def _check_auth(self) -> None:
            if not backend.auth_token:
                return
            auth_header = self.headers.get("Authorization", "")
            token_header = self.headers.get("X-Explorer-Token", "")
            provided = ""
            if auth_header.startswith("Bearer "):
                provided = auth_header[len("Bearer ") :].strip()
            elif token_header:
                provided = token_header.strip()
            if not provided or not hmac.compare_digest(provided, backend.auth_token):
                raise ApiError(HTTPStatus.UNAUTHORIZED, "Invalid or missing API token.", "unauthorized")

        def _read_json_body(self) -> dict[str, Any]:
            raw_length = self.headers.get("Content-Length", "0")
            try:
                content_length = int(raw_length)
            except ValueError as exc:
                raise ApiError(HTTPStatus.BAD_REQUEST, "Invalid Content-Length header.", "bad_request") from exc
            if content_length == 0:
                return {}
            if content_length < 0 or content_length > MAX_REQUEST_BODY_BYTES:
                raise ApiError(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, "Request body too large.", "payload_too_large")
            raw_bytes = self.rfile.read(content_length)
            try:
                parsed = json.loads(raw_bytes.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError) as exc:
                raise ApiError(HTTPStatus.BAD_REQUEST, "Invalid JSON payload.", "invalid_json") from exc
            if not isinstance(parsed, dict):
                raise ApiError(HTTPStatus.BAD_REQUEST, "JSON payload must be an object.", "invalid_json")
            return parsed

        def _dispatch(self, method: str) -> None:
            parsed = urlparse(self.path)
            route = parsed.path.rstrip("/") or "/"
            query = parse_qs(parsed.query)

            def q(name: str, default: str = "") -> str:
                values = query.get(name)
                return values[0] if values else default

            def q_bool(name: str, default: bool = False) -> bool:
                val = q(name, "").strip().lower()
                if not val:
                    return default
                return val in {"1", "true", "yes", "on"}

            try:
                if method == "OPTIONS":
                    self.send_response(HTTPStatus.NO_CONTENT)
                    self._apply_cors_headers()
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return

                if route != "/api/health":
                    self._check_auth()

                if method == "GET" and route == "/api/health":
                    self._send_json(HTTPStatus.OK, backend.health())
                elif method == "GET" and route == "/api/roots":
                    self._send_json(HTTPStatus.OK, {"roots": backend.list_roots()})
                elif method == "GET" and route == "/api/list":
                    result = backend.list_directory(
                        q("path") or None,
                        search=q("search"),
                        entry_type=q("type", "all"),
                        extension_filter=q("extension"),
                        include_hidden=q_bool("include_hidden", False),
                        sort_by=q("sort_by", "name"),
                        order=q("order", "asc"),
                        folders_first=q_bool("folders_first", True),
                        recursive=q_bool("recursive", False),
                    )
                    self._send_json(HTTPStatus.OK, result)
                elif method == "GET" and route == "/api/info":
                    target = q("path")
                    if not target:
                        raise ApiError(HTTPStatus.BAD_REQUEST, "Missing 'path' query parameter.", "missing_path")
                    self._send_json(HTTPStatus.OK, backend.get_info(target))
                elif method == "GET" and route == "/api/preview":
                    target = q("path")
                    if not target:
                        raise ApiError(HTTPStatus.BAD_REQUEST, "Missing 'path' query parameter.", "missing_path")
                    self._send_json(HTTPStatus.OK, backend.preview_file(target))
                elif method == "GET" and route == "/api/raw":
                    target = q("path")
                    if not target:
                        raise ApiError(HTTPStatus.BAD_REQUEST, "Missing 'path' query parameter.", "missing_path")
                    data, mime_type, filename = backend.read_raw_file(target)
                    is_safe_inline = mime_type.startswith("image/") or mime_type.startswith("text/")
                    as_attachment = q_bool("download", False) or not is_safe_inline
                    self._send_bytes(
                        HTTPStatus.OK,
                        data,
                        content_type=mime_type,
                        filename=filename,
                        as_attachment=as_attachment,
                    )
                elif method == "GET" and route == "/api/tree":
                    depth_raw = q("depth", "1")
                    try:
                        depth = int(depth_raw)
                    except ValueError as exc:
                        raise ApiError(HTTPStatus.BAD_REQUEST, "Invalid 'depth' parameter.", "bad_request") from exc
                    self._send_json(HTTPStatus.OK, backend.get_tree(q("path") or None, depth=depth))
                elif method == "POST" and route == "/api/mkdir":
                    body = self._read_json_body()
                    entry = backend.create_directory(body.get("parent"), body.get("name"))
                    self._send_json(HTTPStatus.CREATED, {"entry": entry})
                elif method == "POST" and route == "/api/file":
                    body = self._read_json_body()
                    entry = backend.create_file(
                        body.get("parent"),
                        body.get("name"),
                        body.get("content", ""),
                    )
                    self._send_json(HTTPStatus.CREATED, {"entry": entry})
                elif method in {"PATCH", "PUT"} and route == "/api/rename":
                    body = self._read_json_body()
                    raw_path = body.get("path")
                    if not isinstance(raw_path, str) or not raw_path.strip():
                        raise ApiError(HTTPStatus.BAD_REQUEST, "Missing 'path' field.", "missing_path")
                    entry = backend.rename_entry(raw_path, body.get("newName") or body.get("new_name"))
                    self._send_json(HTTPStatus.OK, {"entry": entry})
                elif method == "POST" and route == "/api/copy":
                    body = self._read_json_body()
                    sources = body.get("sources")
                    if sources is None and isinstance(body.get("source"), str):
                        sources = [body["source"]]
                    if not isinstance(sources, list) or not all(isinstance(s, str) for s in sources):
                        raise ApiError(HTTPStatus.BAD_REQUEST, "'sources' must be a list of path strings.", "invalid_sources")
                    destination = body.get("destination")
                    if destination is not None and not isinstance(destination, str):
                        raise ApiError(HTTPStatus.BAD_REQUEST, "'destination' must be a string.", "invalid_destination")
                    copied = backend.copy_entries(sources, destination)
                    self._send_json(HTTPStatus.CREATED, {"entries": copied, "count": len(copied)})
                elif method == "POST" and route == "/api/move":
                    body = self._read_json_body()
                    sources = body.get("sources")
                    if sources is None and isinstance(body.get("source"), str):
                        sources = [body["source"]]
                    if not isinstance(sources, list) or not all(isinstance(s, str) for s in sources):
                        raise ApiError(HTTPStatus.BAD_REQUEST, "'sources' must be a list of path strings.", "invalid_sources")
                    destination = body.get("destination")
                    if not isinstance(destination, str) or not destination.strip():
                        raise ApiError(HTTPStatus.BAD_REQUEST, "Missing 'destination' field.", "missing_destination")
                    moved = backend.move_entries(sources, destination)
                    self._send_json(HTTPStatus.OK, {"entries": moved, "count": len(moved)})
                elif method == "DELETE" and route == "/api/delete":
                    body = self._read_json_body()
                    paths = body.get("paths")
                    if paths is None:
                        single = body.get("path") or q("path")
                        if isinstance(single, str) and single.strip():
                            paths = [single]
                    if not isinstance(paths, list) or not all(isinstance(p, str) for p in paths):
                        raise ApiError(HTTPStatus.BAD_REQUEST, "'paths' must be a list of path strings.", "invalid_paths")
                    recursive = bool(body.get("recursive", q_bool("recursive", True)))
                    result = backend.delete_entries(paths, recursive=recursive)
                    self._send_json(HTTPStatus.OK, result)
                else:
                    raise ApiError(HTTPStatus.NOT_FOUND, f"Unknown endpoint: {method} {route}", "not_found")
            except ApiError as err:
                self._send_json(err.status, {"error": err.message, "code": err.code})
            except Exception:
                traceback.print_exc()
                self._send_json(
                    HTTPStatus.INTERNAL_SERVER_ERROR,
                    {"error": "Unexpected internal server error.", "code": "internal_error"},
                )

        def do_OPTIONS(self) -> None:  # noqa: N802
            self._dispatch("OPTIONS")

        def do_GET(self) -> None:  # noqa: N802
            self._dispatch("GET")

        def do_POST(self) -> None:  # noqa: N802
            self._dispatch("POST")

        def do_PATCH(self) -> None:  # noqa: N802
            self._dispatch("PATCH")

        def do_PUT(self) -> None:  # noqa: N802
            self._dispatch("PUT")

        def do_DELETE(self) -> None:  # noqa: N802
            self._dispatch("DELETE")

    return ExplorerRequestHandler


def create_server(
    host: str,
    port: int,
    root: Path,
    *,
    allow_all_drives: bool = False,
    auth_token: str | None = None,
) -> ThreadingHTTPServer:
    backend = FileExplorerBackend(
        root,
        allow_all_drives=allow_all_drives,
        auth_token=auth_token,
    )
    return ThreadingHTTPServer((host, port), make_handler(backend))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Run the local filesystem REST API for the Flutter File Explorer."
    )
    parser.add_argument("--host", default=DEFAULT_HOST, help=f"Bind address (default: {DEFAULT_HOST})")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help=f"Port (default: {DEFAULT_PORT})")
    parser.add_argument(
        "--root",
        default=str(Path.home()),
        help="Root directory exposed by the API (default: user home directory)",
    )
    parser.add_argument(
        "--allow-all-drives",
        action="store_true",
        help="Allow browsing outside --root (e.g., all Windows drive letters).",
    )
    parser.add_argument(
        "--token",
        default=os.environ.get("EXPLORER_API_TOKEN"),
        help="Optional bearer token required on API requests (env: EXPLORER_API_TOKEN).",
    )
    args = parser.parse_args(argv)

    server = create_server(
        args.host,
        args.port,
        Path(args.root),
        allow_all_drives=args.allow_all_drives,
        auth_token=args.token,
    )
    print(f"File Explorer API listening on http://{args.host}:{args.port}", flush=True)
    print(f"Root directory: {Path(args.root).expanduser().resolve()}", flush=True)
    if args.allow_all_drives:
        print("Mode: all drives enabled", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down server...")
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
