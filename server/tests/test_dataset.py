"""The training set: masked, de-duplicated, split once and for all, validated by people."""

import json

import pytest

from phishguard_server import dataset, review
from phishguard_server.analysis.community import text_id

SCAM = "Your parcel is held at the depot, pay the 2 dollar fee today to receive it"


def test_texts_are_masked_like_in_the_app():
    text = (
        "Call +216 98 123 456 or 22333444 or 21625069123, card 4111 1111 1111 1111, "
        "CIN 01234567 https://x.tn/98123456"
    )
    masked = dataset.mask(text)
    assert masked == (
        "Call [PHONE] or [PHONE] or [PHONE], card [CARD], CIN [CIN] https://x.tn/98123456"
    )


def test_language_is_guessed_when_missing():
    assert dataset.guess_language("مرحبا، طردك في الانتظار") == "ar"
    assert dataset.guess_language("Votre colis est bloqué") == "fr"
    assert dataset.guess_language("Your parcel is held") == "en"


def test_copies_of_one_campaign_land_in_the_same_split():
    a = dataset.make_example(
        "Dear Lisa, your login code LV288 is ready, value 3852", "scam", "t", "t"
    )
    b = dataset.make_example(
        "Dear Lisa, your login code Av8d68 is ready, value 3834", "scam", "t", "t"
    )
    assert a["id"] != b["id"]
    assert a["group"] == b["group"] and a["split"] == b["split"]
    assert a["split"] in ("train", "test")


def test_bad_examples_are_refused():
    assert dataset.make_example("too short", "scam", "t", "t") is None
    assert dataset.make_example(SCAM, "maybe", "t", "t") is None


def test_import_skips_duplicates_and_caps_a_campaign(stores, tmp_path):
    lines = [{"text": SCAM, "label": "scam"}, {"text": SCAM + " ", "label": "scam"}]
    lines += [
        {
            "text": f"Dear Lisa, your login code {chr(65 + i)}{i}{chr(75 + i)} is ready, value {i}",
            "label": "scam",
        }
        for i in range(6)
    ]
    path = tmp_path / "set.jsonl"
    path.write_text("\n".join(json.dumps(x) for x in lines), encoding="utf-8")
    assert dataset.import_file(stores, path, "test set", "test") == 1 + dataset.MAX_PER_GROUP
    assert dataset.import_file(stores, path, "test set", "test") == 0  # Nothing twice.


def test_export_keeps_train_and_test_apart(stores, tmp_path):
    examples = [
        dataset.make_example(
            f"Message number {w} about the meeting with the team", "legit", "t", "t"
        )
        for w in ("one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten")
    ]
    dataset.add_examples(stores, examples)
    info = dataset.export(stores, tmp_path)
    train = (tmp_path / "train.jsonl").read_text(encoding="utf-8").splitlines()
    test = (tmp_path / "test.jsonl").read_text(encoding="utf-8").splitlines()
    assert len(train) + len(test) == info["total"] == 10
    assert not set(train) & set(test)
    assert json.loads((tmp_path / "dataset_info.json").read_text())["datasetHash"]


def test_an_approved_report_becomes_a_training_example(stores):
    stores.scam_candidates.append({"id": text_id(SCAM), "maskedText": SCAM, "receivedAt": "1"})
    review.decide(stores, review.pending(stores)[0], approve=True)
    [example] = stores.training_examples.all()
    assert example["label"] == "scam" and example["validatedBy"] == "team review"


def test_a_rejected_report_is_not_a_training_example(stores):
    stores.scam_candidates.append({"id": text_id(SCAM), "maskedText": SCAM, "receivedAt": "1"})
    review.decide(stores, review.pending(stores)[0], approve=False)
    assert stores.training_examples.all() == []


def test_a_trained_model_is_recorded(stores, tmp_path):
    metrics = {"version": "v1", "test": {"precision": 0.96, "recall": 0.8}}
    path = tmp_path / "metrics.json"
    path.write_text(json.dumps(metrics), encoding="utf-8")
    dataset.register_model(stores, path)
    assert stores.model_versions.all()[0]["test"]["precision"] == 0.96


def test_the_seed_file_is_valid():
    seed = dataset.Path(dataset.__file__).parent / "data" / "training_seed.jsonl"
    rows = [json.loads(line) for line in seed.read_text(encoding="utf-8").splitlines()]
    assert len(rows) > 5000
    assert {r["label"] for r in rows} == {"scam", "legit"}
    assert {r["language"] for r in rows} == {"fr", "en", "ar"}


@pytest.mark.parametrize(
    "text, masked",
    [
        ("Call 55 12 34 56 now", "Call [PHONE] now"),
        ("Call +216 55 12 34 56 now", "Call [PHONE] now"),
        ("Call +33 6 12 34 56 78 now", "Call [PHONE] now"),
        ("Call 5512 3456 now", "Call [PHONE] now"),
        ("Code 4821 55 12 34 56", "Code 4821 [PHONE]"),
        ("Le 25-12-2026, 25 12 2026 ou 2026-12-25", "Le 25-12-2026, 25 12 2026 ou 2026-12-25"),
        ("Le 22.12.26 14:30, 2.500 DT", "Le 22.12.26 14:30, 2.500 DT"),
    ],
)
def test_phones_are_masked_in_any_grouping_but_not_dates(text, masked):
    assert dataset.mask(text) == masked
