"""Integration tests for the File Explorer local REST backend."""

from __future__ import annotations

import json
import tempfile
import threading
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import ProxyHandler, Request, build_opener

_LOOPBACK_OPENER = build_opener(ProxyHandler({}))

from server import create_server


class FileExplorerBackendTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmpdir = tempfile.TemporaryDirectory()
        self.root = Path(self._tmpdir.name).resolve()

        # Seed sample files & directories
        (self.root / "Documents").mkdir()
        (self.root / "Images").mkdir()
        (self.root / "Code").mkdir()
        (self.root / "Documents" / "notes.txt").write_text("hello world", encoding="utf-8")
        (self.root / "Documents" / "report.pdf").write_bytes(b"%PDF-1.4 sample data")
        (self.root / "Images" / "photo.png").write_bytes(b"\x89PNG" + b"0" * 50)
        (self.root / "Code" / "main.dart").write_text("void main() {}", encoding="utf-8")
        (self.root / "alpha.txt").write_text("a" * 10, encoding="utf-8")
        (self.root / "zeta.py").write_text("print('hi')" * 5, encoding="utf-8")
        (self.root / ".hidden_file").write_text("secret", encoding="utf-8")

        self.server = create_server("127.0.0.1", 0, self.root)
        self.port = self.server.server_address[1]
        self.base_url = f"http://127.0.0.1:{self.port}"
        self._thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self._thread.start()

    def tearDown(self) -> None:
        self.server.shutdown()
        self.server.server_close()
        self._thread.join(timeout=2)
        self._tmpdir.cleanup()

    def _request(
        self,
        method: str,
        path: str,
        *,
        query: dict[str, str] | None = None,
        body: dict | None = None,
    ) -> tuple[int, dict]:
        url = f"{self.base_url}{path}"
        if query:
            url = f"{url}?{urlencode(query)}"
        data = json.dumps(body).encode("utf-8") if body is not None else None
        headers = {"Accept": "application/json"}
        if data is not None:
            headers["Content-Type"] = "application/json"
        req = Request(url, data=data, method=method, headers=headers)
        try:
            with _LOOPBACK_OPENER.open(req, timeout=5) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except HTTPError as err:
            with err:
                body_text = err.read().decode("utf-8")
                return err.code, json.loads(body_text) if body_text else {"error": err.reason}

    def test_health_and_roots(self) -> None:
        status, health = self._request("GET", "/api/health")
        self.assertEqual(status, 200)
        self.assertEqual(health["status"], "ok")
        self.assertEqual(Path(health["root"]), self.root)

        status, roots = self._request("GET", "/api/roots")
        self.assertEqual(status, 200)
        self.assertGreaterEqual(len(roots["roots"]), 1)

    def test_list_hidden_filter_and_sort(self) -> None:
        status, listing = self._request("GET", "/api/list")
        self.assertEqual(status, 200)
        names = [e["name"] for e in listing["entries"]]
        self.assertNotIn(".hidden_file", names)
        # Folders first, alphabetical
        self.assertEqual(names[:3], ["Code", "Documents", "Images"])

        status, with_hidden = self._request(
            "GET", "/api/list", query={"include_hidden": "true", "sort_by": "name", "order": "desc"}
        )
        self.assertEqual(status, 200)
        hidden_names = [e["name"] for e in with_hidden["entries"]]
        self.assertIn(".hidden_file", hidden_names)

        status, filtered = self._request("GET", "/api/list", query={"type": "code", "recursive": "true"})
        self.assertEqual(status, 200)
        self.assertEqual({e["name"] for e in filtered["entries"]}, {"main.dart", "zeta.py"})

    def test_recursive_search(self) -> None:
        status, res = self._request(
            "GET", "/api/list", query={"search": "note", "recursive": "true"}
        )
        self.assertEqual(status, 200)
        self.assertEqual([e["name"] for e in res["entries"]], ["notes.txt"])

    def test_crud_mkdir_create_rename_move_delete(self) -> None:
        # 1. Create folder
        status, created_dir = self._request(
            "POST", "/api/mkdir", body={"parent": str(self.root), "name": "Archive"}
        )
        self.assertEqual(status, 201)
        archive_path = created_dir["entry"]["path"]

        # 2. Duplicate folder fails with 409
        status, _ = self._request(
            "POST", "/api/mkdir", body={"parent": str(self.root), "name": "Archive"}
        )
        self.assertEqual(status, 409)

        # 3. Create file
        status, created_file = self._request(
            "POST",
            "/api/file",
            body={"parent": archive_path, "name": "todo.md", "content": "- buy milk\n"},
        )
        self.assertEqual(status, 201)
        todo_path = created_file["entry"]["path"]

        # 4. Rename file
        status, renamed = self._request(
            "PATCH",
            "/api/rename",
            body={"path": todo_path, "newName": "tasks.md"},
        )
        self.assertEqual(status, 200)
        tasks_path = renamed["entry"]["path"]
        self.assertEqual(renamed["entry"]["name"], "tasks.md")

        # 5. Move file into Documents
        docs_path = str(self.root / "Documents")
        status, moved = self._request(
            "POST",
            "/api/move",
            body={"sources": [tasks_path], "destination": docs_path},
        )
        self.assertEqual(status, 200)
        moved_path = moved["entries"][0]["path"]
        self.assertTrue(Path(moved_path).exists())
        self.assertEqual(Path(moved_path).parent, Path(docs_path))

        # 6. Prevent moving a folder into itself
        status, _ = self._request(
            "POST",
            "/api/move",
            body={"sources": [archive_path], "destination": archive_path},
        )
        self.assertEqual(status, 400)

        # 7. Delete file and folder
        status, deleted = self._request(
            "DELETE", "/api/delete", body={"paths": [moved_path, archive_path], "recursive": True}
        )
        self.assertEqual(status, 200)
        self.assertEqual(deleted["count"], 2)
        self.assertFalse(Path(moved_path).exists())
        self.assertFalse(Path(archive_path).exists())

    def test_security_prevents_path_traversal_and_root_delete(self) -> None:
        outside = str(self.root.parent)
        status, res = self._request("GET", "/api/list", query={"path": outside})
        self.assertEqual(status, 403)
        self.assertEqual(res["code"], "outside_root")

        status, res = self._request(
            "POST", "/api/mkdir", body={"parent": str(self.root), "name": "../escape"}
        )
        self.assertEqual(status, 400)

        status, res = self._request(
            "DELETE", "/api/delete", body={"paths": [str(self.root)], "recursive": True}
        )
        self.assertEqual(status, 403)

    def test_tree_endpoint(self) -> None:
        status, tree = self._request("GET", "/api/tree", query={"depth": "1"})
        self.assertEqual(status, 200)
        child_names = [c["name"] for c in tree["children"]]
        self.assertEqual(child_names, ["Code", "Documents", "Images"])

    def test_info_preview_raw_and_copy(self) -> None:
        # Folder info summary
        docs_dir = str(self.root / "Documents")
        status, info = self._request("GET", "/api/info", query={"path": docs_dir})
        self.assertEqual(status, 200)
        self.assertEqual(info["fileCount"], 2)
        self.assertGreater(info["totalSize"], 0)

        # Text preview
        notes = str(self.root / "Documents" / "notes.txt")
        status, preview = self._request("GET", "/api/preview", query={"path": notes})
        self.assertEqual(status, 200)
        self.assertEqual(preview["kind"], "text")
        self.assertEqual(preview["content"], "hello world")

        # Image preview metadata + raw endpoint
        photo = str(self.root / "Images" / "photo.png")
        status, img_preview = self._request("GET", "/api/preview", query={"path": photo})
        self.assertEqual(status, 200)
        self.assertEqual(img_preview["kind"], "image")

        raw_url = f"{self.base_url}/api/raw?{urlencode({'path': photo})}"
        with _LOOPBACK_OPENER.open(raw_url, timeout=5) as resp:
            self.assertEqual(resp.status, 200)
            self.assertTrue(resp.headers["Content-Type"].startswith("image/"))
            self.assertTrue(resp.read().startswith(b"\x89PNG"))

        # Duplicate / copy auto-naming
        status, dup = self._request("POST", "/api/copy", body={"sources": [notes]})
        self.assertEqual(status, 201)
        self.assertEqual(dup["entries"][0]["name"], "notes - Copy.txt")
        self.assertTrue(Path(dup["entries"][0]["path"]).exists())

        status, dup2 = self._request("POST", "/api/copy", body={"sources": [notes]})
        self.assertEqual(status, 201)
        self.assertEqual(dup2["entries"][0]["name"], "notes - Copy (2).txt")

        # Disk usage exposed on health
        status, health = self._request("GET", "/api/health")
        self.assertEqual(status, 200)
        self.assertIsNotNone(health["disk"])
        self.assertGreater(health["disk"]["total"], 0)


if __name__ == "__main__":
    unittest.main()
