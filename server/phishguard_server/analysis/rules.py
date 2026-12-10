"""SafetyRules (SD2): fixed rules decide the level, with the trained decision model.

Guard rails, always applied first and never overruled by any model:
1. A blacklisted link is always FRAUDULENT.
2. A brand look-alike on a new, risky or IP-address site is FRAUDULENT.
Then the fixed rules give a level from the evidence:
3. The risk score (sum of weights) decides: 70 points FRAUDULENT, 35 SUSPICIOUS.
4. Hidden instructions for the AI make a message at least SUSPICIOUS.
5. A FAILED check can never give SAFE: the answer becomes UNSURE.
6. A message without a link is SAFE only when its words show no warning sign at all
   and it asks for no call or payment; otherwise it is UNSURE.
And the decision model (a fine-tuned LLM), when it answered:
7. It can make the level stricter: FRAUDULENT from 85 % probability, SUSPICIOUS from 50 %.
8. It can never make a level milder. SAFE stays SAFE only if the model is confident
   (15 % or less); otherwise the answer is UNSURE.
The explaining AI never decides: it only words the level chosen here.
"""

from dataclasses import dataclass

from ..models import DecisionRule, VerdictLevel
from .decision_model import LEGIT_KIND, SCAM_KIND
from .evidence import CheckStatus, Evidence, Signal

FRAUD_SCORE = 70
SUSPICIOUS_SCORE = 35
MODEL_FRAUD = 0.85
MODEL_SUSPICIOUS = 0.5
MODEL_SAFE = 0.15

SEVERITY = {
    VerdictLevel.SAFE: 0,
    VerdictLevel.UNSURE: 1,
    VerdictLevel.SUSPICIOUS: 2,
    VerdictLevel.FRAUDULENT: 3,
}


@dataclass(frozen=True)
class Decision:
    level: VerdictLevel
    risk_score: int
    # Which of the rules above gave the level: shown to the user ("why this level").
    rule: DecisionRule = DecisionRule.NO_WARNING_SIGN


def model_probability(evidence: list[Evidence]) -> float | None:
    return next(
        (
            e.probability
            for e in evidence
            if e.kind in (SCAM_KIND, LEGIT_KIND)
            and e.status == CheckStatus.OK
            and e.probability is not None
        ),
        None,
    )


class SafetyRules:
    def decide(
        self, evidence: list[Evidence], has_links: bool, asks_call_or_money: bool = False
    ) -> Decision:
        decision = self._fixed_rules(evidence, has_links, asks_call_or_money)
        p = model_probability(evidence)
        if p is None or decision.rule in (
            DecisionRule.BLACKLISTED_LINK,
            DecisionRule.LOOKALIKE_ON_RISKY_SITE,
        ):
            return decision

        model_level = (
            VerdictLevel.FRAUDULENT
            if p >= MODEL_FRAUD
            else VerdictLevel.SUSPICIOUS
            if p >= MODEL_SUSPICIOUS
            else None
        )
        if model_level and SEVERITY[model_level] > SEVERITY[decision.level]:
            score = max(decision.risk_score, round(p * 100))
            if model_level == VerdictLevel.SUSPICIOUS:
                score = max(score, SUSPICIOUS_SCORE)
            return Decision(model_level, min(score, 100), DecisionRule.DECISION_MODEL)
        if decision.level == VerdictLevel.SAFE and p > MODEL_SAFE:
            return Decision(
                VerdictLevel.UNSURE, max(decision.risk_score, 40), DecisionRule.MODEL_NOT_SURE
            )
        return decision

    def _fixed_rules(
        self, evidence: list[Evidence], has_links: bool, asks_call_or_money: bool
    ) -> Decision:
        kinds = {e.kind for e in evidence if e.status == CheckStatus.OK}
        score = min(100, sum(e.weight for e in evidence if e.status == CheckStatus.OK))
        failed = any(e.status == CheckStatus.FAILED for e in evidence)

        if any(e.kind == "blacklisted" and e.signal == Signal.DANGER for e in evidence):
            return Decision(VerdictLevel.FRAUDULENT, max(score, 90), DecisionRule.BLACKLISTED_LINK)
        if "lookalike" in kinds and kinds & {"new_domain", "risky_tld", "ip_address", "punycode"}:
            return Decision(
                VerdictLevel.FRAUDULENT, max(score, 85), DecisionRule.LOOKALIKE_ON_RISKY_SITE
            )
        if score >= FRAUD_SCORE:
            return Decision(VerdictLevel.FRAUDULENT, score, DecisionRule.HIGH_SCORE)
        if score >= SUSPICIOUS_SCORE:
            return Decision(
                VerdictLevel.SUSPICIOUS, max(score, SUSPICIOUS_SCORE), DecisionRule.MEDIUM_SCORE
            )
        if "prompt_injection" in kinds:
            return Decision(
                VerdictLevel.SUSPICIOUS,
                max(score, SUSPICIOUS_SCORE),
                DecisionRule.HIDDEN_INSTRUCTIONS,
            )
        if failed:
            return Decision(VerdictLevel.UNSURE, max(score, 40), DecisionRule.CHECK_FAILED)
        if not has_links and (score > 0 or asks_call_or_money):
            return Decision(VerdictLevel.UNSURE, max(score, 40), DecisionRule.NO_LINK_WITH_SIGNS)
        return Decision(VerdictLevel.SAFE, min(score, 20), DecisionRule.NO_WARNING_SIGN)
