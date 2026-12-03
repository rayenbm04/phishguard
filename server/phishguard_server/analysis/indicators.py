"""IndicatorReport: the explainability checklist shown in the app (XAI).

Every warning sign PhishGuard looks for is listed, found or not, with the points it added
to the risk score and the parts of the message that triggered it. It is built from the
evidence only (never from the AI), so it cannot show a sign that no check found.
"""

import unicodedata
from dataclasses import dataclass

from ..models import Indicator, IndicatorStatus, Severity
from .evidence import CheckStatus, Evidence, Signal

MAX_MATCHES = 6


@dataclass(frozen=True)
class IndicatorDef:
    id: str
    kinds: frozenset[str]  # Evidence kinds that mean "detected".
    checked_by: frozenset[str] = frozenset()  # Evidence kinds of a check that found nothing.
    sources: frozenset[str] = frozenset()  # Pipeline step names whose timeout makes it unknown.
    needs_link: bool = False  # Only meaningful when the message has a link.


def _d(id_, kinds, checked_by=(), sources=(), needs_link=False) -> IndicatorDef:
    return IndicatorDef(
        id_, frozenset(kinds), frozenset(checked_by), frozenset(sources), needs_link
    )


# The order is the order of the checklist when nothing is detected.
CATALOG: tuple[IndicatorDef, ...] = (
    _d("dangerous_link", {"blacklisted", "flagged_once"}, {"link_reputation"},
       {"Link reputation"}, needs_link=True),
    _d("lookalike_link", {"lookalike", "punycode", "ip_address"}, (), {"Domain check"},
       needs_link=True),
    _d("new_site", {"new_domain", "young_domain"}, {"domain_age"}, {"Domain check"},
       needs_link=True),
    _d("hidden_address", {"shortener", "risky_tld"}, (), {"Domain check"}, needs_link=True),
    _d("known_scam", {"known_scam"}),
    _d("asks_secret", {"asks_secret"}),
    _d("payment_request", {"small_fee"}),
    _d("urgency", {"pressure", "account_threat"}),
    _d("prize", {"prize"}),
    _d("call_back", {"call_back"}),
    _d("impersonation", {"new_number"}),
    _d("hidden_instructions", {"prompt_injection"}),
)  # fmt: skip


def _fold(text: str) -> tuple[str, list[int]]:
    """Lower case without accents, and for each folded character its index in [text]."""
    folded: list[str] = []
    index: list[int] = []
    for i, char in enumerate(text):
        for part in unicodedata.normalize("NFKD", char.lower()):
            if not unicodedata.combining(part):
                folded.append(part)
                index.append(i)
    return "".join(folded), index


def locate(text: str, term: str) -> str | None:
    """The part of [text] that matches [term], ignoring case and accents, as written."""
    term_folded, _ = _fold(term.strip())
    if not term_folded:
        return None
    folded, index = _fold(text)
    start = folded.find(term_folded)
    if start < 0:
        return None
    end = start + len(term_folded) - 1
    return text[index[start] : index[end] + 1]


class IndicatorReport:
    def build(self, evidence: list[Evidence], has_links: bool, text: str) -> list[Indicator]:
        indicators = [self._one(d, evidence, has_links, text) for d in CATALOG]
        rank = {
            IndicatorStatus.DETECTED: 0,
            IndicatorStatus.UNAVAILABLE: 1,
            IndicatorStatus.NOT_DETECTED: 2,
            IndicatorStatus.NOT_APPLICABLE: 3,
        }
        # Detected first (most points first), then the checks that could not run.
        return sorted(indicators, key=lambda i: (rank[i.status], -i.points))

    def _one(self, d: IndicatorDef, evidence: list[Evidence], has_links: bool, text: str):
        found = [
            e
            for e in evidence
            if e.kind in d.kinds
            and e.status == CheckStatus.OK
            and e.signal in (Signal.DANGER, Signal.WARNING)
        ]
        if found:
            main = max(found, key=lambda e: e.weight)
            return Indicator(
                id=d.id,
                status=IndicatorStatus.DETECTED,
                severity=Severity.HIGH
                if any(e.signal == Signal.DANGER for e in found)
                else Severity.MEDIUM,
                points=sum(e.weight for e in found),
                source=main.source,
                detail=main.detail if main.kind != "prompt_injection" else None,
                matches=self._matches(found, text),
                checked_at=main.checked_at,
            )
        if d.needs_link and not has_links:
            return Indicator(
                id=d.id, status=IndicatorStatus.NOT_APPLICABLE, severity=Severity.NONE, points=0
            )

        related = [e for e in evidence if e.kind in d.checked_by or e.kind in d.kinds]
        failed = [e for e in related if e.status == CheckStatus.FAILED] + [
            e for e in evidence if e.status == CheckStatus.FAILED and e.source in d.sources
        ]
        if failed:
            # The source only: a failure's detail may hold internal error text.
            return Indicator(
                id=d.id,
                status=IndicatorStatus.UNAVAILABLE,
                severity=Severity.NONE,
                points=0,
                source=failed[0].source,
            )
        clean = [e for e in related if e.status == CheckStatus.OK]
        if not clean and any(e.status == CheckStatus.NOT_APPLICABLE for e in related):
            na = next(e for e in related if e.status == CheckStatus.NOT_APPLICABLE)
            return Indicator(
                id=d.id,
                status=IndicatorStatus.NOT_APPLICABLE,
                severity=Severity.NONE,
                points=0,
                source=na.source,
                detail=na.detail,
            )
        main = clean[0] if clean else None
        return Indicator(
            id=d.id,
            status=IndicatorStatus.NOT_DETECTED,
            severity=Severity.NONE,
            points=0,
            source=main.source if main else "PhishGuard",
            detail=main.detail if main else None,
            checked_at=main.checked_at if main else None,
        )

    @staticmethod
    def _matches(found: list[Evidence], text: str) -> list[str]:
        out: list[str] = []
        for e in found:
            for term in e.matches:
                part = locate(text, term)
                if part and part not in out:
                    out.append(part)
        return out[:MAX_MATCHES]
