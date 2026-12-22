"""Where the server keeps verdicts (for statistics), feedback and scam reports.

Two interchangeable backends with the same two methods (append, all):
- Firestore (Firebase), in production: set FIREBASE_SERVICE_ACCOUNT (see docs/FIREBASE.md);
- JSON Lines files under server/var/, on a PC and in the tests.

Never stored: the text of a message, except the masked text the user explicitly reports.
The app talks only to this server: it has no Firebase key and no account.
"""

import base64
import json
import logging
import threading
from pathlib import Path
from typing import Any, Protocol


class StorageError(Exception):
    """The database could not be reached or refused the operation."""


class Store(Protocol):
    def append(self, record: dict[str, Any]) -> None: ...

    def all(self) -> list[dict[str, Any]]: ...


class JsonlStore:
    def __init__(self, path: Path) -> None:
        self.path = path
        self._lock = threading.Lock()

    def append(self, record: dict[str, Any]) -> None:
        line = json.dumps(record, ensure_ascii=False, default=str)
        with self._lock:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            with self.path.open("a", encoding="utf-8") as f:
                f.write(line + "\n")

    def all(self) -> list[dict[str, Any]]:
        if not self.path.is_file():
            return []
        rows = []
        for line in self.path.read_text(encoding="utf-8").splitlines():
            if line.strip():
                try:
                    rows.append(json.loads(line))
                except json.JSONDecodeError:
                    continue  # A half-written line after a crash.
        return rows


WRITE_SECONDS = 5.0
READ_SECONDS = 30.0


class RememberedStore:
    """Reads [store] once, then keeps its records in memory: /stats never reads the whole
    database again. Right while this server is the only one that writes them."""

    def __init__(self, store: Store) -> None:
        self._store = store
        self._rows: list[dict[str, Any]] | None = None
        self._lock = threading.Lock()

    def append(self, record: dict[str, Any]) -> None:
        self._store.append(record)
        with self._lock:
            if self._rows is not None:
                self._rows.append(record)

    def all(self) -> list[dict[str, Any]]:
        with self._lock:
            if self._rows is None:
                self._rows = self._store.all()
            return list(self._rows)


class FirestoreStore:
    """One Firestore collection. [client] is a google.cloud.firestore.Client (or a fake)."""

    def __init__(self, client: Any, collection: str) -> None:
        # Imported here: the files backend does not need it.
        from google.api_core.retry import Retry

        self.collection = client.collection(collection)
        # The library's own limits (60 s to write, 300 s to read) outlast the app's patience.
        self._write = {"retry": Retry(timeout=WRITE_SECONDS), "timeout": WRITE_SECONDS}
        self._read = {"retry": Retry(predicate=lambda _exc: False), "timeout": READ_SECONDS}

    def append(self, record: dict[str, Any]) -> None:
        try:
            # A verdict keeps its own id, so sending it twice does not count it twice.
            if "id" in record:
                self.collection.document(str(record["id"])).set(record, **self._write)
            else:
                self.collection.add(record, **self._write)
        except Exception as exc:  # The SDK raises many types (network, auth, quota).
            raise StorageError(f"Firestore write failed: {exc.__class__.__name__}") from exc

    def all(self) -> list[dict[str, Any]]:
        try:
            return [doc.to_dict() for doc in self.collection.stream(**self._read)]
        except Exception as exc:
            raise StorageError(f"Firestore read failed: {exc.__class__.__name__}") from exc


def parse_service_account(value: str) -> dict[str, Any]:
    """The service account key, given as its JSON text or as that text in base64."""
    text = value.strip()
    if not text.startswith("{"):
        try:
            text = base64.b64decode(text, validate=True).decode("utf-8")
        except ValueError as exc:
            raise ValueError("FIREBASE_SERVICE_ACCOUNT is neither JSON nor base64 JSON") from exc
    info = json.loads(text)
    if info.get("type") != "service_account" or "project_id" not in info:
        raise ValueError("FIREBASE_SERVICE_ACCOUNT is not a Firebase service account key")
    return info


def firestore_client(service_account: str) -> Any:
    """A Firestore client for the project of the service account key."""
    # Imported here: the files backend (PC, tests) does not need the Firebase SDK.
    import firebase_admin
    from firebase_admin import credentials, firestore

    info = parse_service_account(service_account)
    try:
        app = firebase_admin.get_app("phishguard")
    except ValueError:
        app = firebase_admin.initialize_app(credentials.Certificate(info), name="phishguard")
    return firestore.client(app)


COLLECTIONS = (
    "verdicts",  # One line per analysis: level and score, never the message.
    "feedback",  # Ratings and "this is a scam" reports.
    "scam_candidates",  # Masked texts reported as scams, waiting for the team's review.
    "scam_reviews",  # The team's decision on each candidate (approved or rejected).
    "known_texts",  # Approved scam texts: new messages are compared with them.
    "known_links",  # Links of confirmed scams (learned from Safe Browsing / VirusTotal).
    "training_examples",  # Labelled, masked texts that train the decision model.
    "model_versions",  # Each trained decision model: date, data used, test results.
)


class Stores:
    """The collections of the server (SD6: FeedbackRepository and KnownScamRepository)."""

    verdicts: Store
    feedback: Store
    scam_candidates: Store
    scam_reviews: Store
    known_texts: Store
    known_links: Store
    training_examples: Store
    model_versions: Store

    def __init__(self, data_dir: Path, firestore: Any = None) -> None:
        self.backend = "firestore" if firestore is not None else "files"
        for name in COLLECTIONS:
            store: Store = (
                FirestoreStore(firestore, name)
                if firestore is not None
                else JsonlStore(data_dir / f"{name}.jsonl")
            )
            if firestore is not None and name in ("verdicts", "feedback"):
                store = RememberedStore(store)
            setattr(self, name, store)

    @classmethod
    def from_settings(cls, data_dir: Path, service_account: str) -> "Stores":
        if not service_account:
            return cls(data_dir)
        try:
            return cls(data_dir, firestore_client(service_account))
        except Exception as exc:
            # A wrong key must not take the whole API down: analysis keeps working, and
            # /health says "files" so the mistake is visible.
            logging.getLogger("uvicorn.error").error(
                "Firebase not used (%s: %s); keeping data in files", exc.__class__.__name__, exc
            )
            return cls(data_dir)
