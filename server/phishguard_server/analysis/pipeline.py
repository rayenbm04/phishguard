"""AnalysisPipeline (SD2): guard -> clues -> checks -> rules -> AI explanation."""

import asyncio
import logging
import time
from datetime import datetime, timezone
from uuid import uuid4

import httpx

from ..config import Settings
from ..models import AnalyseRequest, Verdict
from .cache import ReputationCache
from .clients import RdapClient, SafeBrowsingClient, VirusTotalClient
from .clues import ClueExtractor, Clues, ClueType
from .community import CommunityIntel
from .contacts import OfficialContactDirectory
from .decision_model import DecisionModelCheck, DecisionModelClient, parse_languages
from .domain_check import DomainCheck
from .evidence import Evidence
from .explainer import LLMExplainer
from .indicators import IndicatorReport
from .injection_guard import InjectionGuard
from .known_scams import KnownScamMatcher
from .link_reputation import LinkReputationCheck
from .llm import LLMClient
from .rules import SafetyRules
from .text_heuristics import TextHeuristicCheck

# uvicorn prints this logger in the server console.
log = logging.getLogger("uvicorn.error")


class AnalysisPipeline:
    def __init__(self, settings: Settings, http: httpx.AsyncClient) -> None:
        self.settings = settings
        self.guard = InjectionGuard()
        self.extractor = ClueExtractor()
        self.links = LinkReputationCheck(
            SafeBrowsingClient(http, settings.safe_browsing_key),
            VirusTotalClient(http, settings.virustotal_key),
            ReputationCache(),
        )
        self.domains = DomainCheck(RdapClient(http))
        self.known_scams = KnownScamMatcher()
        # Empty until main.py gives it the database (lists learned from past scams).
        self.community = CommunityIntel()
        self.text_check = TextHeuristicCheck()
        # The trained decision LLM; its answer is weighed by SafetyRules, never trusted alone.
        self.decision = DecisionModelCheck(
            DecisionModelClient(
                http,
                settings.decision_model_url,
                settings.decision_model_token,
                settings.decision_model_api,
                settings.decision_timeout,
            ),
            settings.decision_timeout,
            parse_languages(settings.decision_languages),
        )
        self.rules = SafetyRules()
        self.indicators = IndicatorReport()
        self.contacts = OfficialContactDirectory()
        self.explainer = LLMExplainer(
            LLMClient(http, settings.llm_provider, settings.llm_api_key, settings.llm_model)
        )

    async def run(self, request: AnalyseRequest) -> Verdict:
        started = time.monotonic()
        text = request.message.text
        evidence: list[Evidence] = []

        found = self.guard.scan(text)
        if found:
            text = self.guard.sanitize(text)
            evidence.append(self.guard.evidence(found))

        clues = self.extractor.extract(text, request.source_app)
        self.community.refresh_if_old()
        evidence += self.known_scams.run(text)
        evidence += self.community.check_text(text)
        evidence += self.text_check.run(text, clues)
        evidence += self.community.check_links(clues)
        # Link checks and the decision model run at the same time.
        network, model = await asyncio.gather(
            self._network_checks(clues), self.decision.run(text, request.message.language)
        )
        evidence += network + model

        has_links = bool(clues.links)
        asks = bool(clues.of(ClueType.PHONE) or clues.of(ClueType.AMOUNT))
        decision = self.rules.decide(evidence, has_links, asks)

        budget = self.settings.total_budget
        if self.decision.client.enabled:
            budget += max(0.0, self.decision.timeout - Settings.decision_timeout)
        # At least explain_min: slow link checks must not leave the AI too little time to answer.
        time_left = max(budget - (time.monotonic() - started), self.settings.explain_min)
        summary, reasons, advice = await self.explainer.explain(
            decision,
            evidence,
            has_links,
            self.contacts.contacts_for(evidence),
            text,
            request.reply_language or request.message.language,
            timeout=time_left,
        )
        if self.explainer.last_error:
            log.warning("AI explanation not used: %s", self.explainer.last_error)
        # After the explanation, so saving a new scam link never eats the time budget.
        await self.community.learn(evidence)
        verdict = Verdict(
            id=str(uuid4()),
            level=decision.level,
            risk_score=decision.risk_score,
            summary=summary,
            checked_at=datetime.now(timezone.utc),
            reasons=reasons,
            advice=advice,
            decided_by=decision.rule,
            # Highlights point into the text the app sent (before injection cleaning).
            indicators=self.indicators.build(evidence, has_links, request.message.text),
        )
        verdict._decision_model = self.decision.answer_of(evidence)
        return verdict

    async def _network_checks(self, clues: Clues) -> list[Evidence]:
        if not clues.links:
            return []
        checks = {"Link reputation": self.links, "Domain check": self.domains}
        # Each check fills its own list, so a timeout or an error keeps what it already found.
        found: dict[str, list[Evidence]] = {name: [] for name in checks}
        tasks = [asyncio.create_task(c.run(clues, found[name])) for name, c in checks.items()]
        _done, pending = await asyncio.wait(tasks, timeout=self.settings.checks_timeout)
        evidence: list[Evidence] = []
        for name, task in zip(checks, tasks, strict=True):
            evidence += found[name]
            if task in pending:
                task.cancel()
                evidence.append(Evidence.failed(name, "timeout", "No answer in time"))
            elif task.exception() is not None:
                evidence.append(Evidence.failed(name, "error", repr(task.exception())))
        return evidence
