"""DecisionModelCheck: the trained decision LLM, served by decision_space/.

The model reads the masked text and answers the probability that it is a scam. It is trained
on the training_examples collection (python -m phishguard_server.dataset, training/README.md).

Its answer is one piece of evidence: SafetyRules keep the last word (a blacklisted link is
always a scam, a failed check is never "safe", the model can never make a level milder).
When the model is not set up, is asleep or does not answer in time, the fixed rules decide
alone, exactly as before: its absence never makes a verdict "safe".
"""

import asyncio
import json
import logging
from dataclasses import dataclass

import httpx

from ..models import Language
from .evidence import CheckStatus, Evidence, Signal

log = logging.getLogger("uvicorn.error")

SOURCE = "PhishGuard decision model"
SCAM_KIND = "model_scam"
LEGIT_KIND = "model_legit"
MAX_CHARS = 5000  # The longest message the API accepts: the model reads all of it.


@dataclass(frozen=True)
class Prediction:
    scam_probability: float
    version: str


class DecisionModelError(Exception):
    """The model gave no usable answer (not set up, asleep, timeout, error)."""


class DecisionModelClient:
    """api="rest": POST {url}/predict. api="gradio": the Gradio API of a ZeroGPU Space
    (POST /gradio_api/call/predict, then read the result event); the token is then a
    Hugging Face token, so the GPU time counts against that account's free quota."""

    def __init__(
        self,
        http: httpx.AsyncClient,
        url: str,
        token: str = "",
        api: str = "rest",
        timeout: float = 4.0,
    ) -> None:
        self.http, self.url, self.token = http, url.rstrip("/"), token
        self.api = api if api in ("rest", "gradio") else "rest"
        # Per request: the shared client's 3.5 s would cut a ZeroGPU call waiting for its GPU.
        self.timeout = httpx.Timeout(timeout)

    @property
    def enabled(self) -> bool:
        return bool(self.url)

    async def predict(self, text: str) -> Prediction:
        if not self.enabled:
            raise DecisionModelError("DECISION_MODEL_URL is not set")
        headers = {"Authorization": f"Bearer {self.token}"} if self.token else {}
        try:
            if self.api == "gradio":
                data = await self._gradio(text[:MAX_CHARS], headers)
            else:
                response = await self.http.post(
                    f"{self.url}/predict",
                    json={"text": text[:MAX_CHARS]},
                    headers=headers,
                    timeout=self.timeout,
                )
                if response.status_code != 200:
                    raise DecisionModelError(f"model answered HTTP {response.status_code}")
                data = response.json()
        except httpx.HTTPError as exc:
            raise DecisionModelError(f"model unreachable: {type(exc).__name__}") from exc
        except (ValueError, KeyError, TypeError, IndexError) as exc:
            raise DecisionModelError("model answer is not valid") from exc
        try:
            probability = float(data["scam_probability"])
            version = str(data.get("model_version") or "unknown")
        except (ValueError, KeyError, TypeError) as exc:
            raise DecisionModelError("model answer is not valid") from exc
        if not 0.0 <= probability <= 1.0:
            raise DecisionModelError("model probability is out of range")
        return Prediction(probability, version)

    async def _gradio(self, text: str, headers: dict[str, str]) -> dict:
        """Gradio API: start a call, then read its events until "complete" (or "error")."""
        start = await self.http.post(
            f"{self.url}/gradio_api/call/predict",
            json={"data": [text]},
            headers=headers,
            timeout=self.timeout,
        )
        if start.status_code != 200:
            raise DecisionModelError(f"model answered HTTP {start.status_code}")
        event_id = start.json()["event_id"]
        result = await self.http.get(
            f"{self.url}/gradio_api/call/predict/{event_id}", headers=headers, timeout=self.timeout
        )
        if result.status_code != 200:
            raise DecisionModelError(f"model answered HTTP {result.status_code}")
        event = ""
        for line in result.text.splitlines():
            if line.startswith("event:"):
                event = line.removeprefix("event:").strip()
            elif line.startswith("data:") and event in ("complete", "error"):
                if event == "error":
                    raise DecisionModelError("model returned an error")
                return json.loads(line.removeprefix("data:").strip())[0]
        raise DecisionModelError("model gave no result")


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
            # In the server log: why the rules decided alone (unreachable, timeout, error...).
            log.warning("Decision model not used: %s", reason)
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
