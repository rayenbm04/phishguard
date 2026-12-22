"""Storage backends: Firestore (production) and files (PC, tests) behave the same."""

import base64
import json

import pytest
from fastapi.testclient import TestClient

from phishguard_server.main import app, get_pipeline, get_stores
from phishguard_server.storage import (
    FirestoreStore,
    JsonlStore,
    StorageError,
    Stores,
    parse_service_account,
)

from .fakes import FakeWeb, pipeline

KEY = {"type": "service_account", "project_id": "phishguard-test", "private_key": "x"}


class FakeDoc:
    def __init__(self, data):
        self._data = data

    def to_dict(self):
        return dict(self._data)


class FakeCollection:
    def __init__(self, fail=False):
        self.docs: dict[str, dict] = {}
        self.fail = fail

    def document(self, doc_id):
        collection = self

        class Ref:
            def set(self, data, **_limits):
                if collection.fail:
                    raise ConnectionError("offline")
                collection.docs[doc_id] = dict(data)

        return Ref()

    def add(self, data, **_limits):
        if self.fail:
            raise ConnectionError("offline")
        self.docs[f"auto-{len(self.docs)}"] = dict(data)

    def stream(self, **_limits):
        if self.fail:
            raise ConnectionError("offline")
        return [FakeDoc(d) for d in self.docs.values()]


class FakeFirestore:
    """Stands in for google.cloud.firestore.Client: no test ever calls Firebase."""

    def __init__(self, fail=False):
        self.collections: dict[str, FakeCollection] = {}
        self.fail = fail

    def collection(self, name):
        return self.collections.setdefault(name, FakeCollection(self.fail))


@pytest.mark.parametrize("backend", ["files", "firestore"])
def test_both_backends_append_and_read(tmp_path, backend):
    store = (
        JsonlStore(tmp_path / "x.jsonl")
        if backend == "files"
        else FirestoreStore(FakeFirestore(), "x")
    )
    store.append({"a": 1})
    store.append({"b": 2})
    assert sorted(store.all(), key=str) == [{"a": 1}, {"b": 2}]


def test_a_verdict_sent_twice_is_counted_once():
    store = FirestoreStore(FakeFirestore(), "verdicts")
    store.append({"id": "v1", "level": "SAFE"})
    store.append({"id": "v1", "level": "SAFE"})
    assert len(store.all()) == 1


def test_firestore_errors_become_storage_errors():
    store = FirestoreStore(FakeFirestore(fail=True), "feedback")
    with pytest.raises(StorageError):
        store.append({"rating": 4})
    with pytest.raises(StorageError):
        store.all()


def test_stores_use_files_without_a_firebase_key(tmp_path):
    assert Stores.from_settings(tmp_path, "").backend == "files"
    # A broken key falls back to files instead of stopping the API.
    assert Stores.from_settings(tmp_path, json.dumps(KEY)).backend == "files"
    assert Stores(tmp_path, FakeFirestore()).backend == "firestore"


def test_service_account_as_json_or_base64():
    text = json.dumps(KEY)
    assert parse_service_account(text)["project_id"] == "phishguard-test"
    encoded = base64.b64encode(text.encode()).decode()
    assert parse_service_account(encoded)["project_id"] == "phishguard-test"
    with pytest.raises(ValueError):
        parse_service_account("not a key")
    with pytest.raises(ValueError):
        parse_service_account(json.dumps({"type": "user"}))


@pytest.fixture
def restore_pipeline():
    """Other test modules set their own fake pipeline: put it back afterwards."""
    previous = app.dependency_overrides.get(get_pipeline)
    yield
    if previous is None:
        app.dependency_overrides.pop(get_pipeline, None)
    else:
        app.dependency_overrides[get_pipeline] = previous


def test_firestore_keeps_the_same_records_as_the_files(tmp_path, restore_pipeline):
    db = FakeFirestore()
    stores = Stores(tmp_path, db)
    app.dependency_overrides[get_stores] = lambda: stores
    app.dependency_overrides[get_pipeline] = lambda: pipeline(FakeWeb(listed={"amende-tn.info"}))
    client = TestClient(app)
    body = {
        "message": {"text": "Votre amende : https://amende-tn.info/pay", "maskedItems": 0,
                    "language": "fr"},
        "appVersion": "test",
    }  # fmt: skip
    verdict = client.post("/analyse", json=body).json()
    saved = db.collection("verdicts").docs[verdict["id"]]
    assert saved["level"] == "FRAUDULENT"
    assert "amende" not in str(saved)  # Privacy: never the message.

    report = {"verdictId": verdict["id"], "reportedAsScam": True, "maskedText": "Payez [PHONE]"}
    assert client.post("/feedback", json=report).status_code == 201
    assert len(db.collection("scam_candidates").docs) == 1
    assert client.get("/stats").json()["verdicts"]["total"] == 1


def test_a_database_outage_never_blocks_a_verdict(tmp_path, restore_pipeline):
    stores = Stores(tmp_path, FakeFirestore(fail=True))
    app.dependency_overrides[get_stores] = lambda: stores
    app.dependency_overrides[get_pipeline] = lambda: pipeline(FakeWeb())
    client = TestClient(app)
    body = {"message": {"text": "Bonjour", "maskedItems": 0, "language": "fr"}, "appVersion": "t"}
    assert client.post("/analyse", json=body).status_code == 200
    # Feedback and statistics say so clearly (the app shows "could not send").
    assert client.post("/feedback", json={"verdictId": "x", "rating": 5}).status_code == 503
    assert client.get("/stats").status_code == 503


def test_statistics_read_the_database_once(tmp_path):
    db = FakeFirestore()
    stores = Stores(tmp_path, db)
    stores.verdicts.append({"id": "v1"})
    assert len(stores.verdicts.all()) == 1
    db.collection("verdicts").fail = True  # A second read would raise.
    assert len(stores.verdicts.all()) == 1
    db.collection("verdicts").fail = False
    stores.verdicts.append({"id": "v2"})
    assert len(stores.verdicts.all()) == 2
