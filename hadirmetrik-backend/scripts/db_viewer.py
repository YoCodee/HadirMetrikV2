#!/usr/bin/env python3
"""
HadirMetrik Lightweight SQLite Database Viewer (Zero external dependencies)
Run:
    python scripts/db_viewer.py --port 8088
Open in browser:
    http://127.0.0.1:8088
"""

from __future__ import annotations

import argparse
import html
import json
import sqlite3
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

DEFAULT_DB = Path(__file__).resolve().parent.parent / "database" / "database.sqlite"


def get_connection(db_path: Path) -> sqlite3.Connection:
    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    return conn


def list_tables(conn: sqlite3.Connection) -> list[tuple[str, int]]:
    cur = conn.cursor()
    names = [
        r[0]
        for r in cur.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
        )
    ]
    out = []
    for name in names:
        cnt = cur.execute(f'SELECT COUNT(*) FROM "{name}"').fetchone()[0]
        out.append((name, cnt))
    return out


def format_cell(value: object) -> str:
    if value is None:
        return '<span class="null">NULL</span>'
    text = str(value)
    if (text.startswith("{") and text.endswith("}")) or (text.startswith("[") and text.endswith("]")):
        try:
            parsed = json.loads(text)
            # Collapse huge embedding arrays for readability in presentation
            if isinstance(parsed, dict) and "embeddings" in parsed and isinstance(parsed["embeddings"], list):
                summary = dict(parsed)
                summary["embeddings"] = f"[{len(parsed['embeddings'])} vectors x 512-D ArcFace]"
                pretty = json.dumps(summary, indent=2, ensure_ascii=False)
            else:
                pretty = json.dumps(parsed, indent=2, ensure_ascii=False)
            if len(pretty) > 220:
                short = html.escape(pretty[:180] + " ...")
                full = html.escape(pretty)
                return f'<details><summary class="json-sum">{short}</summary><pre class="json-pre">{full}</pre></details>'
            return f'<pre class="json-pre">{html.escape(pretty)}</pre>'
        except Exception:
            pass
    if len(text) > 120:
        return f'<details><summary>{html.escape(text[:100])}...</summary><div class="full-text">{html.escape(text)}</div></details>'
    return html.escape(text)


def render_page(db_path: Path, selected_table: str | None, search: str, limit: int) -> str:
    if not db_path.exists():
        return f"<h1>Database tidak ditemukan: {html.escape(str(db_path))}</h1>"

    conn = get_connection(db_path)
    try:
        tables = list_tables(conn)
        table_names = [t[0] for t in tables]
        if not selected_table or selected_table not in table_names:
            for preferred in ("employees", "attendance_records", "face_templates", "users"):
                if preferred in table_names:
                    selected_table = preferred
                    break
            else:
                selected_table = table_names[0] if table_names else None

        sidebar_items = []
        for name, cnt in tables:
            active = "active" if name == selected_table else ""
            url = f"/?table={urllib.parse.quote(name)}"
            sidebar_items.append(
                f'<a class="nav-item {active}" href="{url}"><span>{html.escape(name)}</span><span class="badge">{cnt}</span></a>'
            )

        content_html = "<p>Tidak ada tabel di database.</p>"
        if selected_table:
            cur = conn.cursor()
            cols_info = cur.execute(f'PRAGMA table_info("{selected_table}")').fetchall()
            col_names = [c["name"] for c in cols_info]

            where_sql = ""
            params: list[str] = []
            if search.strip():
                likes = [f'CAST("{c}" AS TEXT) LIKE ?' for c in col_names]
                where_sql = "WHERE " + " OR ".join(likes)
                params = [f"%{search.strip()}%"] * len(col_names)

            order_col = "id" if "id" in col_names else "rowid"
            total_filtered = cur.execute(
                f'SELECT COUNT(*) FROM "{selected_table}" {where_sql}', params
            ).fetchone()[0]
            rows = cur.execute(
                f'SELECT * FROM "{selected_table}" {where_sql} ORDER BY "{order_col}" DESC LIMIT ?',
                [*params, limit],
            ).fetchall()

            schema_pills = " ".join(
                f'<span class="col-pill"><b>{html.escape(c["name"])}</b> <small>{html.escape(c["type"] or "TEXT")}</small></span>'
                for c in cols_info
            )

            ths = "".join(f"<th>{html.escape(c)}</th>" for c in col_names)
            trs = []
            for row in rows:
                tds = "".join(f"<td>{format_cell(row[c])}</td>" for c in col_names)
                trs.append(f"<tr>{tds}</tr>")
            body_rows = "".join(trs) if trs else f'<tr><td colspan="{max(1, len(col_names))}" class="empty">Tidak ada data.</td></tr>'

            content_html = f"""
            <div class="topbar">
              <div>
                <h1>{html.escape(selected_table)}</h1>
                <div class="meta">Menampilkan {len(rows)} dari {total_filtered} baris · Urut terbaru ({html.escape(order_col)} DESC)</div>
              </div>
              <form class="search-form" method="get" action="/">
                <input type="hidden" name="table" value="{html.escape(selected_table)}" />
                <input type="text" name="q" value="{html.escape(search)}" placeholder="Cari isi tabel..." />
                <button type="submit">Cari</button>
                <a class="btn-refresh" href="/?table={urllib.parse.quote(selected_table)}">Refresh</a>
              </form>
            </div>
            <details class="schema-box">
              <summary>Struktur Kolom ({len(cols_info)} kolom)</summary>
              <div class="schema-pills">{schema_pills}</div>
            </details>
            <div class="table-wrap">
              <table>
                <thead><tr>{ths}</tr></thead>
                <tbody>{body_rows}</tbody>
              </table>
            </div>
            """

        size_kb = round(db_path.stat().st_size / 1024, 1)
        return f"""<!doctype html>
<html lang="id">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>HadirMetrik DB Viewer — {html.escape(selected_table or 'SQLite')}</title>
  <style>
    * {{ box-sizing: border-box; }}
    body {{ margin: 0; font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif; background: #f4f6f3; color: #1a241b; display: flex; min-height: 100vh; }}
    aside {{ width: 270px; background: #1e2d20; color: #e8efe8; display: flex; flex-direction: column; flex-shrink: 0; height: 100vh; position: sticky; top: 0; }}
    .brand {{ padding: 18px 18px 12px; border-bottom: 1px solid rgba(255,255,255,0.1); }}
    .brand h2 {{ margin: 0; font-size: 16px; letter-spacing: 0.2px; }}
    .brand small {{ color: #9eb39f; font-size: 12px; display: block; margin-top: 4px; }}
    .nav {{ overflow-y: auto; padding: 10px; flex: 1; }}
    .nav-item {{ display: flex; justify-content: space-between; align-items: center; padding: 8px 10px; border-radius: 8px; color: #d6e2d7; text-decoration: none; font-size: 13px; margin-bottom: 2px; }}
    .nav-item:hover {{ background: rgba(255,255,255,0.08); }}
    .nav-item.active {{ background: #3b6e42; color: #fff; font-weight: 600; }}
    .badge {{ background: rgba(255,255,255,0.14); padding: 2px 7px; border-radius: 99px; font-size: 11px; }}
    main {{ flex: 1; padding: 22px 26px; min-width: 0; }}
    .topbar {{ display: flex; justify-content: space-between; align-items: center; gap: 16px; flex-wrap: wrap; margin-bottom: 14px; }}
    .topbar h1 {{ margin: 0; font-size: 22px; }}
    .meta {{ color: #5b6a5c; font-size: 13px; margin-top: 3px; }}
    .search-form {{ display: flex; gap: 8px; align-items: center; }}
    .search-form input[type="text"] {{ padding: 8px 12px; border: 1px solid #cdd6ce; border-radius: 8px; font-size: 13px; width: 220px; }}
    .search-form button, .btn-refresh {{ padding: 8px 14px; border-radius: 8px; border: none; background: #2f5c35; color: #fff; font-size: 13px; cursor: pointer; text-decoration: none; font-weight: 600; }}
    .btn-refresh {{ background: #e3ebe4; color: #1e2d20; }}
    .schema-box {{ background: #fff; border: 1px solid #dce3dd; border-radius: 10px; padding: 10px 14px; margin-bottom: 14px; font-size: 13px; }}
    .schema-box summary {{ cursor: pointer; font-weight: 600; color: #2f5c35; }}
    .schema-pills {{ display: flex; flex-wrap: wrap; gap: 6px; margin-top: 10px; }}
    .col-pill {{ background: #f1f5f1; border: 1px solid #dce3dd; border-radius: 6px; padding: 3px 8px; font-size: 12px; }}
    .col-pill small {{ color: #667567; }}
    .table-wrap {{ background: #fff; border: 1px solid #dce3dd; border-radius: 12px; overflow: auto; max-height: calc(100vh - 185px); box-shadow: 0 1px 3px rgba(0,0,0,0.04); }}
    table {{ width: 100%; border-collapse: collapse; font-size: 13px; }}
    th {{ position: sticky; top: 0; background: #eef3ee; text-align: left; padding: 10px 12px; border-bottom: 1px solid #d5dfd6; font-weight: 600; white-space: nowrap; }}
    td {{ padding: 9px 12px; border-bottom: 1px solid #edf1ed; vertical-align: top; max-width: 360px; word-break: break-word; }}
    tr:hover td {{ background: #f8fbf8; }}
    .null {{ color: #9aa79b; font-style: italic; font-size: 12px; }}
    .empty {{ text-align: center; padding: 28px; color: #6c7a6d; }}
    .json-pre {{ margin: 4px 0 0; font-size: 11.5px; background: #f5f7f5; padding: 8px; border-radius: 6px; overflow: auto; max-height: 220px; }}
    .json-sum {{ cursor: pointer; font-family: ui-monospace, Consolas, monospace; font-size: 11.5px; color: #2f5c35; }}
  </style>
</head>
<body>
  <aside>
    <div class="brand">
      <h2>HadirMetrik DB Viewer</h2>
      <small>SQLite · {size_kb} KB · {len(tables)} tabel</small>
    </div>
    <div class="nav">{''.join(sidebar_items)}</div>
  </aside>
  <main>{content_html}</main>
</body>
</html>"""
    finally:
        conn.close()


def make_handler(db_path: Path):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self) -> None:
            parsed = urllib.parse.urlparse(self.path)
            qs = urllib.parse.parse_qs(parsed.query)
            table = qs.get("table", [None])[0]
            search = qs.get("q", [""])[0]
            try:
                limit = max(10, min(500, int(qs.get("limit", ["100"])[0])))
            except ValueError:
                limit = 100

            body = render_page(db_path, table, search, limit).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, format: str, *args) -> None:
            return

    return Handler


def main() -> int:
    parser = argparse.ArgumentParser(description="HadirMetrik SQLite Web Viewer")
    parser.add_argument("--db", default=str(DEFAULT_DB), help="Path to SQLite database file")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8088)
    args = parser.parse_args()

    db_path = Path(args.db)
    server = ThreadingHTTPServer((args.host, args.port), make_handler(db_path))
    print(f"HadirMetrik DB Viewer running at http://{args.host}:{args.port} (DB: {db_path})", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
