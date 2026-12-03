"""SafetyRules (SD2): fixed rules decide the level. The AI never decides, it only explains.

1. A blacklisted link is always FRAUDULENT.
2. A brand look-alike on a new, risky or IP-address site is FRAUDULENT.
3. Hidden instructions for the AI make a message at least SUSPICIOUS.
4. Otherwise the risk score (sum of weights) decides.
5. A FAILED check can never give SAFE: the answer becomes UNSURE.
6. A message without a link is SAFE only when its words show no warning sign at all
   and it asks for no call or payment; otherwise it is UNSURE.
"""

from dataclasses import dataclass

from ..models import DecisionRule, VerdictLevel
from .evidence import CheckStatus, Evidence, Signal

FRAUD_SCORE = 70
SUSPICIOUS_SCORE = 35


@dataclass(frozen=True)
class Decision:
    level: VerdictLevel
    risk_score: int
    # Which of the rules above gave the level: shown to the user ("why this level").
    rule: DecisionRule = DecisionRule.NO_WARNING_SIGN


class SafetyRules:
    def decide(
        self, evidence: list[Evidence], has_links: bool, asks_call_or_money: bool = False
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
