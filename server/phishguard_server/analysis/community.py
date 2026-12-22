"""CommunityIntel: what PhishGuard has already learned about scams (SD6).

Two lists, kept in the database and loaded in memory:
- known links: links of confirmed scams. A link is learned automatically when Google
  Safe Browsing or VirusTotal blacklist it, so the next message with the same link is
  caught even if those services are slow, down, or have since removed it;
- known texts: scam messages reported by users AND approved by the team
  (python -m phishguard_server.review). A new message that is the same text, or almost
  (same campaign, other name or amount), is flagged.

Nothing a user sends goes into these lists without that check: a link needs a blacklist,
a text needs a human review.
"""

import asyncio
import hashlib
import logging
import re
import time
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any
from urllib.parse import urlsplit

from .clues import Clues
from .domains import (
    RISKY_TLDS,
    TUNISIAN_BRANDS,
    URL_SHORTENERS,
    host_of,
    lookalike_brand,
    registered_domain,
    tld,
)
from .evidence import CheckStatus, Evidence, Signal
from .known_scams import normalize

log = logging.getLogger("uvicorn.error")

# Sites where everyone can publish: one bad page must not block the whole site,
# so for them only the exact link is learned.
SHARED_SITES = {
    "google.com", "forms.gle", "goo.gl", "facebook.com", "fb.me", "instagram.com",
    "whatsapp.com", "wa.me", "t.me", "telegram.org", "telegram.me", "youtube.com",
    "youtu.be", "microsoft.com", "live.com", "office.com", "sharepoint.com", "1drv.ms",
    "apple.com", "icloud.com", "amazon.com", "dropbox.com", "linktr.ee", "x.com",
    "twitter.com", "tiktok.com", "linkedin.com", "wordpress.com", "notion.site",
    "github.com", "medium.com", "amazonaws.com",
}  # fmt: skip
# Hosting where each customer gets a sub-domain: the sub-domain is learned.
SUBDOMAIN_HOSTS = {
    "github.io", "blogspot.com", "wixsite.com", "weebly.com", "000webhostapp.com",
    "netlify.app", "vercel.app", "pages.dev", "workers.dev", "web.app", "firebaseapp.com",
    "herokuapp.com", "glitch.me", "r2.dev", "duckdns.org", "ngrok.io", "ngrok-free.app",
    "godaddysites.com", "square.site", "webflow.io", "framer.website", "replit.app",
    "appspot.com", "cloudfunctions.net", "azurewebsites.net", "onrender.com", "fly.dev",
    "pythonanywhere.com", "surge.sh", "translate.goog", "ipfs.io", "on.fleek.co",
}  # fmt: skip
OFFICIAL_DOMAINS = {d for brand in TUNISIAN_BRANDS for d in brand.official}

SOURCES_TO_LEARN = {"Google Safe Browsing", "VirusTotal"}
SOURCE = "PhishGuard community"

# Known texts: messages shorter than this are too common to compare.
MIN_WORDS = 6
SIMILAR = 0.6  # Share of word triples in common (Jaccard) to call it the same scam.
TEXT_WEIGHT = 70
REFRESH_SECONDS = 600.0


def _url_key(url: str) -> str:
    parts = urlsplit(url if "://" in url else "http://" + url)
    # No query string: it often carries the victim's e-mail or a tracking id.
    return host_of(url) + parts.path.rstrip("/")


def link_key(url: str) -> str:
    """What is remembered for a dangerous link: the exact link, or its whole site when the
    name itself looks like a scam (a brand look-alike, a risky ending)."""
    host = host_of(url)
    domain = registered_domain(host)
    if domain in SHARED_SITES or domain in URL_SHORTENERS or domain in OFFICIAL_DOMAINS:
        return "url:" + _url_key(url)
    if domain in SUBDOMAIN_HOSTS:
        return "host:" + host
    if lookalike_brand(host) or tld(host) in RISKY_TLDS:
        return "domain:" + domain
    return "url:" + _url_key(url)  # A real site can be hacked: never block all of it.


def _keys_to_look_up(url: str) -> list[str]:
    host = host_of(url)
    return ["url:" + _url_key(url), "host:" + host, "domain:" + registered_domain(host)]


def text_tokens(text: str) -> list[str]:
    """The words of a message, without links, masks, digits, punctuation or accents."""
    text = normalize(text)
    text = re.sub(r"[\d_]+", " ", text)
    text = re.sub(r"[^\w\s]", " ", text)
    return text.split()


def shingles(words: list[str]) -> frozenset[tuple[str, ...]]:
    return frozenset(tuple(words[i : i + 3]) for i in range(len(words) - 2))


def text_id(text: str) -> str:
    """The same id for the same words: a report sent twice is reviewed once."""
    return hashlib.sha256(" ".join(text_tokens(text)).encode()).hexdigest()[:16]


@dataclass(frozen=True)
class KnownText:
    id: str
    shingles: frozenset[tuple[str, ...]]


def _known_text(text: str, id_: str | None = None) -> KnownText | None:
    words = text_tokens(text)
    return KnownText(id_ or text_id(text), shingles(words)) if len(words) >= MIN_WORDS else None


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


class CommunityIntel:
    """[stores] is a storage.Stores (None: nothing is saved, e.g. in some tests)."""

    def __init__(self, stores: Any = None, refresh_seconds: float = REFRESH_SECONDS) -> None:
        self.stores = stores
        self.refresh_seconds = refresh_seconds
        self.links: dict[str, dict[str, Any]] = {}
        self.texts: list[KnownText] = []
        self._loaded_at = 0.0
        self._refresh: asyncio.Task[None] | None = None

    # ---- loading -------------------------------------------------------------

    def load(self) -> None:
        """Reads both lists from the database. Keeps the old lists if it cannot."""
        if self.stores is None:
            return
        from ..storage import StorageError  # Avoids an import cycle.

        try:
            links = self.stores.known_links.all()
            texts = self.stores.known_texts.all()
        except StorageError as exc:
            log.warning("Community lists not refreshed: %s", exc)
            self._loaded_at = time.monotonic()  # Try again later, not at every message.
            return
        self.links = {r["key"]: r for r in links if r.get("key")}
        # Replaced in one go: messages are checked while this runs.
        known = [_known_text(r.get("text", ""), r.get("id")) for r in texts]
        self.texts = [k for k in known if k]
        self._loaded_at = time.monotonic()

    def refresh_if_old(self) -> None:
        """The team approves texts from another computer: reload them now and then, in the
        background. A slow database never delays the message being checked."""
        if self._refresh is not None and not self._refresh.done():
            return
        if self.stores is not None and time.monotonic() - self._loaded_at > self.refresh_seconds:
            self._refresh = asyncio.create_task(asyncio.to_thread(self.load))

    def add_text_in_memory(self, text: str, id_: str | None = None) -> bool:
        known = _known_text(text, id_)
        if known:
            self.texts.append(known)
        return known is not None

    # ---- checks ---------------------------------------------------------------

    def check_links(self, clues: Clues) -> list[Evidence]:
        evidence = []
        for url in clues.links:
            record = next((self.links[k] for k in _keys_to_look_up(url) if k in self.links), None)
            if record is None:
                continue
            first_seen = str(record.get("addedAt", ""))[:10]
            evidence.append(
                Evidence(
                    source=SOURCE,
                    kind="blacklisted",
                    status=CheckStatus.OK,
                    signal=Signal.DANGER,
                    text="This link was already used in a confirmed scam.",
                    detail=(
                        f"{host_of(url)} is on PhishGuard's list of scam links "
                        f"(confirmed by {record.get('source', 'a blacklist')}"
                        + (f" on {first_seen})" if first_seen else ")")
                    ),
                    weight=100,
                    matches=(url,),
                )
            )
        return evidence

    def check_text(self, text: str) -> list[Evidence]:
        words = text_tokens(text)
        if len(words) < MIN_WORDS or not self.texts:
            return []
        mine = shingles(words)
        best = 0.0
        for known in self.texts:
            union = len(mine | known.shingles)
            if union:
                best = max(best, len(mine & known.shingles) / union)
        if best < SIMILAR:
            return []
        return [
            Evidence(
                source=SOURCE,
                kind="known_scam",
                status=CheckStatus.OK,
                signal=Signal.WARNING,
                text="The message is almost the same as a scam already reported and checked.",
                detail=f"{round(best * 100)}% of the message matches a scam approved by the team",
                weight=TEXT_WEIGHT,
            )
        ]

    # ---- learning ---------------------------------------------------------------

    def links_to_learn(self, evidence: list[Evidence]) -> list[dict[str, Any]]:
        """New links that Safe Browsing or VirusTotal just confirmed as dangerous."""
        records: dict[str, dict[str, Any]] = {}
        for e in evidence:
            if not (
                e.kind == "blacklisted"
                and e.signal == Signal.DANGER
                and e.status == CheckStatus.OK
                and e.source in SOURCES_TO_LEARN
            ):
                continue
            for url in e.matches:
                key = link_key(url)
                if key not in self.links and key not in records:
                    records[key] = {
                        "id": hashlib.sha256(key.encode()).hexdigest()[:16],
                        "key": key,
                        "source": e.source,
                        "addedAt": _now(),
                    }
        return list(records.values())

    async def learn(self, evidence: list[Evidence]) -> None:
        from ..storage import StorageError

        async def save(record: dict[str, Any]) -> None:
            try:
                await asyncio.to_thread(self.stores.known_links.append, record)
            except StorageError as exc:
                log.warning("Scam link not saved: %s", exc)

        records = self.links_to_learn(evidence)
        self.links.update({r["key"]: r for r in records})  # Known at once, even if not saved.
        if self.stores is not None:
            await asyncio.gather(*(save(r) for r in records))
