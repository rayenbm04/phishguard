"""Shared models (DTOs), see docs/uml: class diagram 3.

JSON uses camelCase keys so the Flutter app and the server read the same payloads.
"""

from datetime import datetime
from enum import Enum

from pydantic import BaseModel, ConfigDict, Field, PrivateAttr, model_validator
from pydantic.alias_generators import to_camel


class ApiModel(BaseModel):
    model_config = ConfigDict(alias_generator=to_camel, populate_by_name=True)


class Language(str, Enum):
    FRENCH = "fr"
    ARABIC = "ar"
    ENGLISH = "en"


class VerdictLevel(str, Enum):
    FRAUDULENT = "FRAUDULENT"
    SUSPICIOUS = "SUSPICIOUS"
    SAFE = "SAFE"
    UNSURE = "UNSURE"


class DecisionRule(str, Enum):
    """The fixed safety rule that gave the level (see analysis/rules.py)."""

    BLACKLISTED_LINK = "BLACKLISTED_LINK"  # A link is on a list of dangerous sites.
    LOOKALIKE_ON_RISKY_SITE = "LOOKALIKE_ON_RISKY_SITE"  # Imitates a brand on a risky site.
    HIGH_SCORE = "HIGH_SCORE"  # The warning signs add up to 70 points or more.
    MEDIUM_SCORE = "MEDIUM_SCORE"  # 35 points or more.
    HIDDEN_INSTRUCTIONS = "HIDDEN_INSTRUCTIONS"  # Instructions hidden for an automatic checker.
    CHECK_FAILED = "CHECK_FAILED"  # A check could not run: never "safe".
    NO_LINK_WITH_SIGNS = "NO_LINK_WITH_SIGNS"  # No link, but warning words or a call/payment.
    NO_WARNING_SIGN = "NO_WARNING_SIGN"  # Nothing found.
    DECISION_MODEL = "DECISION_MODEL"  # The trained decision model is confident it is a scam.
    MODEL_NOT_SURE = "MODEL_NOT_SURE"  # Rules found nothing, but the model is not sure it is safe.


class IndicatorStatus(str, Enum):
    DETECTED = "DETECTED"  # The sign is in the message.
    NOT_DETECTED = "NOT_DETECTED"  # Checked: the sign is not there.
    UNAVAILABLE = "UNAVAILABLE"  # The check could not run (timeout, service down).
    NOT_APPLICABLE = "NOT_APPLICABLE"  # Nothing to check (no link, a .tn domain's age).


class Severity(str, Enum):
    HIGH = "HIGH"  # Proof of a scam.
    MEDIUM = "MEDIUM"  # A warning sign.
    NONE = "NONE"  # Not detected, unavailable or not applicable.


class Indicator(ApiModel):
    """One warning sign PhishGuard looks for, and what it found. Built from the evidence only."""

    id: str  # A fixed id from analysis/indicators.py: the app names it in the user's language.
    status: IndicatorStatus
    severity: Severity
    points: int = Field(ge=0)  # Points this sign added to the risk score.
    source: str | None = None  # Who found it: "Google Safe Browsing", "RDAP", "PhishGuard"...
    detail: str | None = None  # Technical detail (a domain, a date, the words found).
    matches: list[str] = Field(default_factory=list)  # Exact parts of the message to highlight.
    checked_at: datetime | None = None


class MaskedMessage(ApiModel):
    text: str = Field(min_length=1, max_length=5000)
    masked_items: int = Field(ge=0)
    language: Language


class AnalyseRequest(ApiModel):
    message: MaskedMessage
    source_app: str | None = None
    app_version: str
    # Language of the app: the explanation is written in it. Defaults to the message language.
    reply_language: Language | None = None


class Reason(ApiModel):
    rank: int = Field(ge=1)
    text: str
    evidence_source: str
    evidence_detail: str | None = None
    checked_date: datetime | None = None


class Advice(ApiModel):
    action: str
    official_contact: str | None = None


class Explanation(ApiModel):
    reasons: list[Reason]
    advice: list[Advice]


class Verdict(ApiModel):
    id: str
    level: VerdictLevel
    risk_score: int = Field(ge=0, le=100)
    summary: str
    checked_at: datetime
    reasons: list[Reason] = Field(min_length=1)
    advice: list[Advice] = Field(min_length=1)
    # Explainability (added in v1.1, optional so older apps and saved verdicts still parse).
    decided_by: DecisionRule | None = None
    indicators: list[Indicator] = Field(default_factory=list)
    # The decision model's answer for this message, kept by the server for its usage
    # statistics (never sent to the app): {"probability": 0.97, "version": "v..."} or None.
    _decision_model: dict | None = PrivateAttr(default=None)


class Feedback(ApiModel):
    verdict_id: str = Field(max_length=64)
    rating: int | None = Field(default=None, ge=1, le=5)  # Stars; optional for a report.
    reported_as_scam: bool = False
    masked_text: str | None = Field(default=None, max_length=5000)  # As for a check.
    comment: str | None = Field(default=None, max_length=500)

    @model_validator(mode="after")
    def masked_text_only_when_reported(self) -> "Feedback":
        # Privacy rule: the message text is only sent when the user reports a scam.
        if self.masked_text is not None and not self.reported_as_scam:
            raise ValueError("maskedText is only allowed when reportedAsScam is true")
        if self.rating is None and not self.reported_as_scam:
            raise ValueError("send a rating, a scam report, or both")
        return self
