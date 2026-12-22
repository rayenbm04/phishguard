"""FastAPI entry point: /analyse (SD1-SD3), /feedback (SD6) and /stats (accuracy)."""

import logging
import time
from collections import deque
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from typing import Any

import httpx
from fastapi import BackgroundTasks, Depends, FastAPI, HTTPException, Request
from fastapi.concurrency import run_in_threadpool

from . import __version__
from .analysis import AnalysisPipeline
from .analysis.community import CommunityIntel, text_id
from .config import Settings
from .models import AnalyseRequest, Feedback, Verdict
from .stats import live_stats
from .storage import StorageError, Stores


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    settings = Settings.load()
    app.state.stores = Stores.from_settings(settings.data_dir, settings.firebase_service_account)
    async with httpx.AsyncClient(timeout=settings.http_timeout) as http:
        app.state.pipeline = AnalysisPipeline(settings, http)
        community = CommunityIntel(app.state.stores)
        await run_in_threadpool(community.load)
        app.state.pipeline.community = community
        llm = app.state.pipeline.explainer.llm
        logging.getLogger("uvicorn.error").info(
            "PhishGuard %s | storage: %s | Safe Browsing key: %s | VirusTotal key: %s | "
            "AI: %s (%s), key: %s | decision model: %s | known scam links: %d, texts: %d",
            __version__,
            app.state.stores.backend,
            "set" if settings.safe_browsing_key else "MISSING",
            "set" if settings.virustotal_key else "MISSING",
            llm.provider,
            llm.model,
            "set" if llm.enabled else "MISSING",
            f"on ({settings.decision_languages})" if settings.decision_model_url else "off",
            len(community.links),
            len(community.texts),
        )
        yield


app = FastAPI(title="PhishGuard API", version=__version__, lifespan=lifespan)
log = logging.getLogger("uvicorn.error")


def get_pipeline(request: Request) -> AnalysisPipeline:
    return request.app.state.pipeline


def get_stores(request: Request) -> Stores:
    return request.app.state.stores


# Requests one client may send in a minute, all routes below together.
RATE_LIMIT = 30
RATE_SECONDS = 60.0
recent_requests: dict[str, deque[float]] = {}


async def limit_rate(request: Request) -> None:
    """Protects the free quotas (Firestore, VirusTotal, Groq) from one client's loop."""
    # Render is behind Cloudflare, which sets this header itself. shortcut: on another host a
    # client could forge it, use that host's own header there.
    client = request.headers.get("cf-connecting-ip") or (
        request.client.host if request.client else "unknown"
    )
    now = time.monotonic()
    if len(recent_requests) > 10_000:  # Forget the clients that stopped.
        for key in [k for k, t in recent_requests.items() if now - t[-1] > RATE_SECONDS]:
            del recent_requests[key]
    times = recent_requests.setdefault(client, deque(maxlen=RATE_LIMIT))
    if len(times) == RATE_LIMIT and now - times[0] < RATE_SECONDS:
        raise HTTPException(
            status_code=429,
            detail="Too many requests, try again in a minute",
            headers={"Retry-After": str(int(RATE_SECONDS))},
        )
    times.append(now)


@app.get("/health")
def health(request: Request) -> dict[str, str]:
    stores = getattr(request.app.state, "stores", None)
    return {
        "status": "ok",
        "version": __version__,
        # "firestore" in production once Firebase is set up, "files" otherwise.
        "storage": stores.backend if stores else "unknown",
    }


@app.post(
    "/analyse",
    response_model=Verdict,
    response_model_by_alias=True,
    dependencies=[Depends(limit_rate)],
)
async def analyse(
    request: AnalyseRequest,
    background: BackgroundTasks,
    pipeline: AnalysisPipeline = Depends(get_pipeline),
    stores: Stores = Depends(get_stores),
) -> Verdict:
    verdict = await pipeline.run(request)
    # Kept for the statistics: the verdict only, never the message.
    record = {
        "id": verdict.id,
        "level": verdict.level.value,
        "riskScore": verdict.risk_score,
        "checkedAt": verdict.checked_at.isoformat(),
        "language": request.message.language.value,
        # Which rule set the level, and what the decision model answered: the audit trail
        # that shows when the trained model was used and when it decided.
        "decidedBy": verdict.decided_by.value if verdict.decided_by else None,
        "decisionModel": verdict._decision_model,
    }
    background.add_task(_save_verdict, stores, record)  # After the answer is sent.
    return verdict


def _save_verdict(stores: Stores, record: dict[str, Any]) -> None:
    try:
        stores.verdicts.append(record)
    except StorageError as exc:
        log.warning("Verdict not saved for statistics: %s", exc)


@app.post("/feedback", status_code=201, dependencies=[Depends(limit_rate)])
def feedback(item: Feedback, stores: Stores = Depends(get_stores)) -> dict[str, str]:
    try:
        return _save_feedback(item, stores)
    except StorageError as exc:
        log.warning("Feedback not saved: %s", exc)
        raise HTTPException(
            status_code=503, detail="Feedback could not be saved, try later"
        ) from exc


def _save_feedback(item: Feedback, stores: Stores) -> dict[str, str]:
    now = datetime.now(timezone.utc).isoformat()
    stores.feedback.append(
        {
            "verdictId": item.verdict_id,
            "rating": item.rating,
            "reportedAsScam": item.reported_as_scam,
            "comment": item.comment,
            "receivedAt": now,
        }
    )
    if item.reported_as_scam and item.masked_text:
        # Reviewed by the team (python -m phishguard_server.review) before new messages
        # are compared with it (SD6). Same words, same id: reviewed once.
        stores.scam_candidates.append(
            {
                "id": text_id(item.masked_text),
                "verdictId": item.verdict_id,
                "maskedText": item.masked_text,
                "receivedAt": now,
                "status": "to_review",
            }
        )
    return {"status": "received", "verdictId": item.verdict_id}


@app.get("/stats", dependencies=[Depends(limit_rate)])
def stats(stores: Stores = Depends(get_stores)) -> dict[str, Any]:
    try:
        return live_stats(stores.verdicts.all(), stores.feedback.all())
    except StorageError as exc:
        log.warning("Statistics not available: %s", exc)
        raise HTTPException(status_code=503, detail="Statistics are not available") from exc
