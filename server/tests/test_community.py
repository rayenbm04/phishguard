"""What PhishGuard learns from past scams: known links and approved scam texts (SD6)."""

import asyncio
import json

from fastapi.testclient import TestClient

from phishguard_server import review
from phishguard_server.analysis.community import CommunityIntel, link_key, text_id
from phishguard_server.evaluate import evaluate
from phishguard_server.main import app, get_pipeline
from phishguard_server.models import DecisionRule, VerdictLevel
from phishguard_server.storage import Stores

from .fakes import FakeWeb, pipeline
from .test_pipeline import OLD, request

SCAM = (
    "Bonjour, votre colis est bloque au centre de tri. Pour le recevoir demain, "
    "confirmez votre adresse et reglez les frais de livraison sur notre site"
)

# A "hi mum" scam: no link, no amount. The rules alone find nothing in it.
HI_MUM = (
    "Bonjour maman, c'est moi, mon telephone est casse alors j'utilise celui d'un ami. "
    "Tu peux m'ecrire ici des que tu vois ce message s'il te plait"
)


def run(p, text: str):
    return asyncio.run(p.run(request(text)))


def with_community(web: FakeWeb, stores: Stores | None, keys: bool = True):
    p = pipeline(web, keys)
    p.community = CommunityIntel(stores)
    p.community.load()
    return p


# ---- known links ----------------------------------------------------------------


def test_link_key_keeps_the_site_or_the_exact_page():
    assert link_key("https://secure.amende-tn.info/pay?id=1") == "domain:amende-tn.info"
    # Anyone can publish there: only that page, never the whole site (and no query string,
    # which often holds the victim's e-mail).
    assert link_key("https://docs.google.com/forms/d/abc/?e=me@x.tn") == (
        "url:docs.google.com/forms/d/abc"
    )
    assert link_key("bit.ly/3xYz") == "url:bit.ly/3xYz"
    assert link_key("https://poste.tn/fake") == "url:poste.tn/fake"  # Official site.
    assert link_key("https://colis-tn.netlify.app/x") == "host:colis-tn.netlify.app"
    # A hacked page never blocks a real site, nor everyone under a country's suffix.
    assert link_key("https://github.com/evil/x") == "url:github.com/evil/x"
    assert link_key("http://evil.com.br/x") == "url:evil.com.br/x"
    assert link_key("http://biat-login.com.br/x") == "domain:biat-login.com.br"
    # Google's own test page for Safe Browsing: never the whole of appspot.com.
    assert link_key("http://testsafebrowsing.appspot.com/s/phishing.html") == (
        "host:testsafebrowsing.appspot.com"
    )


def test_a_blacklisted_link_is_learned_and_caught_without_the_blacklist(stores):
    first = with_community(FakeWeb(listed={"amende-tn.info"}), stores)
    run(first, "Votre amende : https://amende-tn.info/pay")
    saved = stores.known_links.all()
    assert [r["key"] for r in saved] == ["domain:amende-tn.info"]
    assert saved[0]["source"] == "Google Safe Browsing"

    # A new server start, and Google no longer lists the site (or cannot be reached).
    later = with_community(FakeWeb(fail={"safebrowsing", "virustotal"}), stores)
    verdict = run(later, "Derniere relance : https://www.amende-tn.info/autre-page")
    assert verdict.level == VerdictLevel.FRAUDULENT
    assert verdict.decided_by == DecisionRule.BLACKLISTED_LINK
    assert any(r.evidence_source == "PhishGuard community" for r in verdict.reasons)
    dangerous = next(i for i in verdict.indicators if i.id == "dangerous_link")
    assert dangerous.status.value == "DETECTED"


def test_a_link_is_saved_once(stores):
    p = with_community(FakeWeb(listed={"amende-tn.info"}), stores)
    run(p, "Votre amende : https://amende-tn.info/pay")
    run(p, "Votre amende : https://amende-tn.info/pay2")
    assert len(stores.known_links.all()) == 1


def test_a_clean_or_suspicious_link_is_never_learned(stores):
    web = FakeWeb(vt_malicious={"risky.top": 1}, created={"risky.top": OLD})
    run(with_community(web, stores), "Voir https://risky.top/a")  # Only one engine: not proof.
    run(with_community(FakeWeb(created={"ok.tn": OLD}), stores), "Voir https://ok.tn/a")
    assert stores.known_links.all() == []


def test_a_known_page_on_a_shared_site_does_not_block_the_site(stores):
    review.add_link(stores, "https://sites.google.com/view/colis-poste-tn")
    p = with_community(FakeWeb(created={"google.com": OLD}), stores)
    known = run(p, "Voir https://sites.google.com/view/colis-poste-tn")
    other = run(p, "Voir https://sites.google.com/view/mon-club")
    assert known.level == VerdictLevel.FRAUDULENT
    assert other.level != VerdictLevel.FRAUDULENT


# ---- known texts ----------------------------------------------------------------


def test_an_approved_text_catches_the_same_campaign_without_link(stores):
    stores.scam_candidates.append({"id": text_id(HI_MUM), "maskedText": HI_MUM, "receivedAt": "1"})
    p = with_community(FakeWeb(), stores)
    variant = HI_MUM.replace("maman", "papa").replace("d'un ami", "d'une amie [NAME]")
    assert run(p, variant).level == VerdictLevel.SAFE  # Not approved yet.

    assert review.decide(stores, review.pending(stores)[0], approve=True) == "approved"
    p = with_community(FakeWeb(), stores)
    verdict = run(p, variant)
    assert verdict.level == VerdictLevel.FRAUDULENT
    known = next(i for i in verdict.indicators if i.id == "known_scam")
    assert known.status.value == "DETECTED"


def test_a_different_message_is_not_matched(stores):
    review.add_text(stores, SCAM, "test")
    p = with_community(FakeWeb(), stores)
    other = "Bonjour, votre colis est arrive. Merci de passer le recuperer au bureau de poste"
    assert p.community.check_text(other) == []
    assert p.community.check_text("colis bloque, frais") == []  # Too short to compare.


def test_reviews_show_each_text_once_and_remember_rejections(stores):
    for verdict_id in ("v1", "v2"):  # The same scam reported twice.
        stores.scam_candidates.append(
            {"id": text_id(SCAM), "verdictId": verdict_id, "maskedText": SCAM, "receivedAt": "1"}
        )
    other = "Felicitations vous avez gagne un iPhone, cliquez vite pour le recevoir chez vous"
    stores.scam_candidates.append({"id": text_id(other), "maskedText": other, "receivedAt": "2"})
    assert [c["id"] for c in review.pending(stores)] == [text_id(SCAM), text_id(other)]

    review.decide(stores, review.pending(stores)[1], approve=False)
    assert [c["id"] for c in review.pending(stores)] == [text_id(SCAM)]
    assert stores.known_texts.all() == []  # A rejected report never becomes a known scam.


def test_a_report_gets_the_id_of_its_text(stores):
    before = app.dependency_overrides.get(get_pipeline)
    app.dependency_overrides[get_pipeline] = lambda: pipeline(FakeWeb())
    try:
        body = {"verdictId": "v1", "reportedAsScam": True, "maskedText": SCAM}
        assert TestClient(app).post("/feedback", json=body).status_code == 201
        assert stores.scam_candidates.all()[0]["id"] == text_id(SCAM)
    finally:
        if before is None:
            app.dependency_overrides.pop(get_pipeline, None)
        else:
            app.dependency_overrides[get_pipeline] = before


def test_import_keeps_only_scam_lines(stores, tmp_path):
    path = tmp_path / "set.jsonl"
    lines = [
        {"label": "scam", "language": "fr", "text": SCAM},
        {"label": "legit", "language": "fr", "text": "Rendez-vous chez le dentiste demain a 10h"},
        {"label": "scam", "language": "fr", "text": "Trop court"},
    ]
    path.write_text("\n".join(json.dumps(x) for x in lines), encoding="utf-8")
    assert review.import_set(stores, path) == 1
    assert review.import_set(stores, path) == 1  # Counted again, but not saved twice.
    assert len(stores.known_texts.all()) == 1


def test_lists_are_reloaded_when_old(stores):
    community = CommunityIntel(stores, refresh_seconds=-1)
    community.load()
    review.add_text(stores, SCAM, "team, from another computer")

    async def refresh():
        community.refresh_if_old()  # In the background: the message being checked goes on.
        await community._refresh

    asyncio.run(refresh())
    assert community.check_text(SCAM)


def test_evaluation_can_use_known_texts_from_another_set(tmp_path):
    measured = tmp_path / "test.jsonl"
    seed = tmp_path / "dev.jsonl"
    variant = SCAM.replace("demain", "ce soir")
    measured.write_text(json.dumps({"label": "scam", "language": "fr", "text": variant}))
    seed.write_text(json.dumps({"label": "scam", "language": "fr", "text": SCAM}))
    _, without = asyncio.run(evaluate(measured))
    _, with_seed = asyncio.run(evaluate(measured, seed=seed))
    assert with_seed[0]["predicted"] == "FRAUDULENT"
    assert with_seed[0]["riskScore"] > without[0]["riskScore"]
