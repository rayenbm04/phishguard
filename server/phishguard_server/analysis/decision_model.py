"""DecisionModelCheck: the trained decision LLM, served by a Hugging Face Space.

The model reads the masked text and answers the probability that it is a scam. It is trained
on the training_examples collection (python -m phishguard_server.dataset, training/README.md).

Its answer is one piece of evidence: SafetyRules keep the last word (a blacklisted link is
always a scam, a failed check is never "safe", the model can never make a level milder).
When the model is not set up, is asleep or does not answer in time, the fixed rules decide
alone, exactly as before: its absence never makes a verdict "safe".
"""

import asyncio
from dataclasses import dataclass

import httpx

from ..models import Language
from .evidence import CheckStatus, Evidence, Signal

SOURCE = "PhishGuard decision model"
SCAM_KIND = "model_scam"
LEGIT_KIND = "model_legit"
MAX_CHARS = 2000


@dataclass(frozen=True)
class Prediction:
    scam_probability: float
    version: str


class DecisionModelError(Exception):
    """The model gave no usable answer (not set up, asleep, timeout, error)."""


class DecisionModelClient:
    def __init__(self, http: httpx.AsyncClient, url: str, token: str = "") -> None:
        self.http, self.url, self.token = http, url.rstrip("/"), token

    @property
    def enabled(self) -> bool:
        return bool(self.url)

    async def predict(self, text: str) -> Prediction:
        if not self.enabled:
            raise DecisionModelError("DECISION_MODEL_URL is not set")
        headers = {"Authorization": f"Bearer {self.token}"} if self.token else {}
        try:
            response = await self.http.post(
                f"{self.url}/predict", json={"text": text[:MAX_CHARS]}, headers=headers
            )
        except httpx.HTTPError as exc:
            raise DecisionModelError(f"model unreachable: {type(exc).__name__}") from exc
        if response.status_code != 200:
            raise DecisionModelError(f"model answered HTTP {response.status_code}")
        try:
            data = response.json()
            probability = float(data["scam_probability"])
            version = str(data.get("model_version") or "unknown")
        except (ValueError, KeyError, TypeError) as exc:
            raise DecisionModelError("model answer is not valid") from exc
        if not 0.0 <= probability <= 1.0:
            raise DecisionModelError("model probability is out of range")
        return Prediction(probability, version)


class DecisionModelCheck:
    def __init__(
        self, client: DecisionModelClient, timeout: float, languages: frozenset[Language]
    ) -> None:
        self.client, self.timeout, self.languages = client, timeout, languages

    @staticmethod
    def answer_of(evidence: list[Evidence]) -> dict | None:
        """What the model answered for this message (for the usage statistics), or None."""
        for e in evidence:
            if e.kind in (SCAM_KIND, LEGIT_KIND) and e.probability is not None:
                version = (e.detail or "").removeprefix("Model ").split(":", 1)[0]
                return {"probability": round(e.probability, 4), "version": version}
        return None

    async def run(self, text: str, language: Language) -> list[Evidence]:
        if not self.client.enabled:
            return []
        if language not in self.languages:
            return [
                _not_used(
                    f"The model is not used for this language ({language.value}) yet: "
                    "not enough training examples"
                )
            ]
        try:
            prediction = await asyncio.wait_for(self.client.predict(text), self.timeout)
        except (DecisionModelError, asyncio.TimeoutError) as exc:
            reason = str(exc) or "no answer in time"
            return [_not_used(f"The model did not answer ({reason}): the fixed rules decided")]
        p = prediction.scam_probability
        detail = f"Model {prediction.version}: {round(p * 100)}% probability of a scam"
        if p >= 0.5:
            return [
                Evidence(
                    source=SOURCE,
                    kind=SCAM_KIND,
                    status=CheckStatus.OK,
                    signal=Signal.WARNING,
                    text="The trained decision model recognises this message as a scam.",
                    detail=detail,
                    probability=p,
                )
            ]
        return [
            Evidence(
                source=SOURCE,
                kind=LEGIT_KIND,
                status=CheckStatus.OK,
                signal=Signal.CLEAN,
                text="The trained decision model does not recognise this message as a scam.",
                detail=detail,
                probability=p,
            )
        ]


def _not_used(detail: str) -> Evidence:
    # NOT_APPLICABLE, not FAILED: without the model the rules decide as they always did.
    return Evidence(
        source=SOURCE,
        kind="decision_model",
        status=CheckStatus.NOT_APPLICABLE,
        signal=Signal.INFO,
        text="The decision model was not used for this message.",
        detail=detail,
    )


def parse_languages(value: str) -> frozenset[Language]:
    """'en,ar' -> {Language.ENGLISH, Language.ARABIC}; unknown codes are ignored."""
    codes = {c.strip().lower() for c in value.split(",") if c.strip()}
    return frozenset(lang for lang in Language if lang.value in codes)
