#!/usr/bin/env python3
"""Import a paperless-ngx export zip into a papra organization.

Uploads each document's newest version, turns tags, correspondents, and
document types into papra tags, and sets the name, date, and notes. Progress
is saved to a state file, so a rerun picks up where the last one stopped.

    PAPRA_API_KEY=... paperless-to-papra.py export.zip --org org_... [--dry-run]
"""

import argparse
import datetime
import json
import mimetypes
import os
import ssl
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid
import zipfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

# Limits from papra 26.7.1's request schemas.
TAG_NAME_MAX = 64
NOTES_MAX = 2048

# paperless-ngx has no colors for these.
CORRESPONDENT_COLOR = "#6B7280"
DOCUMENT_TYPE_COLOR = "#0EA5E9"

REPO_ROOT = Path(__file__).resolve().parent.parent


@dataclass
class Label:
    name: str
    color: str


@dataclass
class Document:
    pk: int
    title: str
    file_name: str
    mime_type: str
    archive_path: str
    created: datetime.date | None
    labels: list[str]
    notes: str


@dataclass
class Plan:
    documents: list[Document]
    labels: dict[str, Label]
    problems: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)


class PapraError(Exception):
    def __init__(self, status: int, body: str):
        super().__init__(f"HTTP {status}: {body}")
        self.status = status


def label_key(name: str) -> str:
    return name.strip().casefold()


def parse_date(value: str | None) -> datetime.date | None:
    # created is a date since paperless-ngx 2.16 and a timestamp before.
    return datetime.date.fromisoformat(value[:10]) if value else None


def newest_version(root: dict, versions: list[dict]) -> dict:
    if not versions:
        return root
    # Mirrors paperless-ngx's versions_newest_first.
    return max(
        versions,
        key=lambda v: (
            v["fields"].get("version_index") is not None,
            v["fields"].get("version_index") or 0,
            v["pk"],
        ),
    )


def build_plan(manifest: list[dict], archive_names: set[str]) -> Plan:
    by_model: dict[str, list[dict]] = {}
    for item in manifest:
        by_model.setdefault(item["model"], []).append(item)

    def live(model: str) -> list[dict]:
        return [i for i in by_model.get(model, []) if not i["fields"].get("deleted_at")]

    label_names: dict[tuple[str, int], Label] = {}
    for model, color in [
        ("documents.tag", None),
        ("documents.correspondent", CORRESPONDENT_COLOR),
        ("documents.documenttype", DOCUMENT_TYPE_COLOR),
    ]:
        for item in by_model.get(model, []):
            label_names[(model, item["pk"])] = Label(
                name=item["fields"]["name"].strip(),
                color=(
                    color or item["fields"].get("color") or CORRESPONDENT_COLOR
                ).upper(),
            )

    notes_by_doc: dict[int, list[dict]] = {}
    for note in live("documents.note"):
        notes_by_doc.setdefault(note["fields"]["document"], []).append(note["fields"])

    versions_by_root: dict[int, list[dict]] = {}
    roots = []
    for doc in live("documents.document"):
        root_pk = doc["fields"].get("root_document")
        if root_pk is None:
            roots.append(doc)
        else:
            versions_by_root.setdefault(root_pk, []).append(doc)

    plan = Plan(documents=[], labels={})
    for root in roots:
        fields = root["fields"]
        source = newest_version(root, versions_by_root.get(root["pk"], []))
        archive_path = source.get("__exported_file_name__")
        file_name = (
            source["fields"].get("original_filename")
            or archive_path
            or f"document-{root['pk']}"
        )
        title = (fields.get("title") or "").strip()
        describe = f"document {root['pk']} ({title or file_name})"

        if archive_path not in archive_names:
            plan.problems.append(
                f"{describe}: {archive_path!r} isn't in the export zip"
            )
            continue

        labels = []
        refs = [("documents.tag", pk) for pk in fields.get("tags", [])]
        refs += [
            (m, fields.get(f))
            for m, f in [
                ("documents.correspondent", "correspondent"),
                ("documents.documenttype", "document_type"),
            ]
            if fields.get(f) is not None
        ]
        for ref in refs:
            label = label_names[ref]
            if not label.name or len(label.name) > TAG_NAME_MAX:
                plan.problems.append(
                    f"{describe}: {ref[0]} {label.name!r} must be 1 to {TAG_NAME_MAX} characters for a papra tag"
                )
                continue
            if label_key(label.name) not in map(label_key, labels):
                plan.labels.setdefault(label_key(label.name), label)
                labels.append(label.name)

        note_texts = [
            n["note"].strip()
            for n in sorted(
                notes_by_doc.get(root["pk"], []), key=lambda n: n["created"]
            )
        ]
        notes = "\n\n".join(t for t in note_texts if t)
        if len(notes) > NOTES_MAX:
            plan.problems.append(
                f"{describe}: notes are {len(notes)} characters; papra holds {NOTES_MAX}"
            )
            continue

        plan.documents.append(
            Document(
                pk=root["pk"],
                title=title,
                file_name=file_name,
                mime_type=source["fields"].get("mime_type")
                or mimetypes.guess_type(file_name)[0]
                or "application/octet-stream",
                archive_path=archive_path,
                created=parse_date(fields.get("created")),
                labels=labels,
                notes=notes,
            )
        )

    root_pks = {r["pk"] for r in roots}
    custom = [
        i
        for i in live("documents.customfieldinstance")
        if i["fields"]["document"] in root_pks
    ]
    if custom:
        plan.warnings.append(
            f"{len(custom)} custom field values aren't imported; papra has no equivalent here"
        )

    return plan


class Papra:
    def __init__(self, base_url: str, api_key: str, org: str, ca_file: Path):
        self.base = f"{base_url.rstrip('/')}/api/organizations/{org}"
        self.api_key = api_key
        self.context = ssl.create_default_context(cafile=ca_file)

    def request(
        self,
        method: str,
        path: str,
        body: bytes | None = None,
        content_type: str | None = None,
    ) -> Any:
        headers = {"Authorization": f"Bearer {self.api_key}"}
        if content_type:
            headers["Content-Type"] = content_type
        req = urllib.request.Request(
            self.base + path, data=body, headers=headers, method=method
        )
        try:
            with urllib.request.urlopen(req, context=self.context) as resp:
                data = resp.read()
        except urllib.error.HTTPError as e:
            raise PapraError(e.code, e.read().decode(errors="replace")) from None
        return json.loads(data) if data else None

    def json(self, method: str, path: str, payload: dict) -> Any:
        return self.request(
            method, path, json.dumps(payload).encode(), "application/json"
        )

    def tags(self) -> list[dict]:
        return self.request("GET", "/tags")["tags"]

    def create_tag(self, label: Label) -> dict:
        return self.json("POST", "/tags", {"name": label.name, "color": label.color})[
            "tag"
        ]

    def upload(self, file_name: str, mime_type: str, data: bytes) -> dict:
        boundary = uuid.uuid4().hex
        fallback = (
            file_name.encode("ascii", "replace")
            .decode()
            .replace("?", "_")
            .replace('"', "_")
            .replace("\\", "_")
        )
        disposition = (
            f'form-data; name="file"; filename="{fallback}"; '
            f"filename*=UTF-8''{urllib.parse.quote(file_name, safe='')}"
        )
        body = (
            f"--{boundary}\r\nContent-Disposition: {disposition}\r\nContent-Type: {mime_type}\r\n\r\n".encode()
            + data
            + f"\r\n--{boundary}--\r\n".encode()
        )
        return self.request(
            "POST", "/documents", body, f"multipart/form-data; boundary={boundary}"
        )["document"]

    def add_tag(self, document_id: str, tag_id: str) -> None:
        try:
            self.json("POST", f"/documents/{document_id}/tags", {"tagId": tag_id})
        except PapraError as e:
            if e.status != 409:  # The document already has it.
                raise

    def update(self, document_id: str, changes: dict) -> None:
        self.json("PATCH", f"/documents/{document_id}", changes)


def load_state(path: Path) -> dict[str, dict]:
    return json.loads(path.read_text()) if path.exists() else {}


def save_state(path: Path, state: dict[str, dict]) -> None:
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(state, indent=2))
    os.replace(tmp, path)


def ensure_tags(papra: Papra, labels: dict[str, Label]) -> dict[str, str]:
    ids = {label_key(t["name"]): t["id"] for t in papra.tags()}
    for key, label in sorted(labels.items()):
        if key not in ids:
            ids[key] = papra.create_tag(label)["id"]
            print(f"created tag {label.name!r}")
    return ids


def changes_for(doc: Document) -> dict:
    changes: dict[str, str] = {}
    if doc.title:
        changes["name"] = doc.title
    if doc.created:
        # Noon UTC renders as the same day from UTC-11 to UTC+11.
        changes["documentDate"] = f"{doc.created.isoformat()}T12:00:00Z"
    if doc.notes:
        changes["notes"] = doc.notes
    return changes


def import_document(
    papra: Papra,
    archive: zipfile.ZipFile,
    doc: Document,
    tag_ids: dict[str, str],
    entry: dict,
) -> None:
    if "id" not in entry:
        entry["id"] = papra.upload(
            doc.file_name, doc.mime_type, archive.read(doc.archive_path)
        )["id"]
    for name in doc.labels:
        papra.add_tag(entry["id"], tag_ids[label_key(name)])
    if changes := changes_for(doc):
        papra.update(entry["id"], changes)
    entry["done"] = True


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument(
        "export", type=Path, help="zip from paperless-ngx's document_exporter --zip"
    )
    parser.add_argument(
        "--org", required=True, help="papra organization ID, the org_... in its URL"
    )
    parser.add_argument("--url", default="https://papra")
    parser.add_argument(
        "--ca-file", type=Path, default=REPO_ROOT / "modules/nixos/caddy-root.crt"
    )
    parser.add_argument(
        "--state", type=Path, help="progress file (default: next to the export)"
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="check the export and stop before writing to papra",
    )
    args = parser.parse_args()

    state_path = args.state or args.export.with_name(
        args.export.name + ".papra-state.json"
    )

    with zipfile.ZipFile(args.export) as archive:
        try:
            manifest = json.loads(archive.read("manifest.json"))
        except KeyError:
            print(
                f"{args.export} has no manifest.json; export without --split-manifest",
                file=sys.stderr,
            )
            return 1

        plan = build_plan(manifest, set(archive.namelist()))
        print(f"{len(plan.documents)} documents and {len(plan.labels)} tags to import")
        for warning in plan.warnings:
            print(f"warning: {warning}", file=sys.stderr)
        if plan.problems:
            print("Fix these in paperless-ngx and export again:", file=sys.stderr)
            for problem in plan.problems:
                print(f"  {problem}", file=sys.stderr)
            return 1
        if args.dry_run:
            return 0

        api_key = os.environ.get("PAPRA_API_KEY")
        if not api_key:
            print("Set PAPRA_API_KEY to a papra API key", file=sys.stderr)
            return 1

        papra = Papra(args.url, api_key, args.org, args.ca_file)
        tag_ids = ensure_tags(papra, plan.labels)
        state = load_state(state_path)
        failures = []
        for i, doc in enumerate(plan.documents, 1):
            entry = state.setdefault(str(doc.pk), {})
            if entry.get("done"):
                continue
            try:
                import_document(papra, archive, doc, tag_ids, entry)
                print(f"[{i}/{len(plan.documents)}] {doc.title or doc.file_name}")
            except PapraError as e:
                if e.status == 409 and "id" not in entry:
                    e = PapraError(
                        409,
                        "papra already has this file, so its metadata wasn't applied",
                    )
                failures.append(
                    f"document {doc.pk} ({doc.title or doc.file_name}): {e}"
                )
            except urllib.error.URLError as e:
                reason = e.reason
                if isinstance(reason, BrokenPipeError):
                    # papra hangs up on an oversized body before it's all sent.
                    reason = (
                        "papra closed the upload, likely over DOCUMENT_STORAGE_MAX_UPLOAD_SIZE"
                    )
                failures.append(
                    f"document {doc.pk} ({doc.title or doc.file_name}): {reason}"
                )
            finally:
                save_state(state_path, state)

    if failures:
        print(
            f"{len(failures)} documents failed; rerun to retry them:", file=sys.stderr
        )
        for failure in failures:
            print(f"  {failure}", file=sys.stderr)
        return 1
    print("done")
    return 0


if __name__ == "__main__":
    sys.exit(main())
