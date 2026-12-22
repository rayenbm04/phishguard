"""ClueExtractor (SD2): finds the parts of a message worth checking."""

import re
from dataclasses import dataclass, field
from enum import Enum


class ClueType(str, Enum):
    LINK = "LINK"
    PHONE = "PHONE"
    AMOUNT = "AMOUNT"
    SENDER = "SENDER"
    URGENT_WORD = "URGENT_WORD"


@dataclass(frozen=True)
class Clue:
    type: ClueType
    value: str


@dataclass
class Clues:
    items: list[Clue] = field(default_factory=list)

    def of(self, kind: ClueType) -> list[str]:
        return [c.value for c in self.items if c.type == kind]

    @property
    def links(self) -> list[str]:
        return self.of(ClueType.LINK)


_TLDS = (
    r"tn|com|net|org|info|xyz|top|online|site|click|live|shop|icu|buzz|ly|me|io|co|"
    r"app|link|vip|support|fr|ma|dz|eg|gov|biz|cfd|sbs|rest|lol|work|monster|"
    r"store|tech|space|website|club|pro|dev|page|cloud|digital|agency|services|finance|"
    r"bank|money|cash|loan|win|bid|trade|date|today|world|life|fun|host|press|email|help|"
    r"center|group|company|delivery|express|review|download|stream|racing|party|asia|mobi|"
    r"name|edu|zip|mov|bond|cyou|quest|beauty|hair|skin|autos|boats|homes|ink|wiki|one|"
    r"ru|su|ua|by|kz|tk|ml|ga|cf|gq|pw|cc|ws|cn|hk|tw|jp|kr|vn|th|ph|id|sg|my|pk|lk|"
    r"uk|eu|ch|lu|nl|pl|cz|sk|hu|ro|bg|gr|tr|rs|hr|si|dk|fi|ee|lt|lv|pt|ie|"
    r"br|mx|ar|cl|pe|ec|uy|ca|au|nz|za|ng|ke|gh|sn|ci|cm|sa|ae|qa|kw|jo|lb|ps|iq|ir|"
    r"tv|fm|gg|gl|gd|vc|im|sh|ac|st|bz|ag|nu"
)
# Endings that are also everyday words ("demain.De", "call.Us"): lower case only, because a
# forgotten space after a full stop is followed by a capital letter.
_WORD_TLDS = r"de|it|es|be|at|in|us|ai|to|no|se|is"
_URL = re.compile(r"(?:https?://|www\.)[^\s<>\"'«»]+", re.IGNORECASE)
# Without http:// or www., any ending counts as a link when a path follows it.
_BARE_LINK = re.compile(
    r"\b(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+"
    rf"(?:(?:{_TLDS}|(?-i:{_WORD_TLDS}))\b(?:/[^\s<>\"'«»]*)?|[a-z]{{2,24}}/[^\s<>\"'«»]+)",
    re.IGNORECASE,
)
_EMAIL = re.compile(r"\b[\w.+-]+@([\w-]+\.)+[a-z]{2,}\b", re.IGNORECASE)
_AMOUNT = re.compile(
    r"\b\d{1,7}(?:[.,]\d{1,3})?\s?(?:DT|TND|dinars?|millimes?|€|EUR|euros?|\$|USD)(?!\w)"
    r"|(?:€|\$)\s?\d{1,7}(?:[.,]\d{1,2})?"
    r"|\d{1,7}(?:[.,]\d{1,3})?\s?(?:د\.ت|دينار)",
    re.IGNORECASE,
)
# Phones were masked on the phone ([PHONE]); short service numbers stay visible.
_PHONE = re.compile(r"\[PHONE\]|(?<!\d)8\d{7}(?=\s|$|[.,;:!?])")
# Other numbers are phones only after a word like call or send, and never when a year.
_SHORT_PHONE = re.compile(
    r"(?:\b(?:call|dial|text|txt|sms|send|reply|t[ée]l|phone|contact|appel|rappel|compos|envoy)"
    r"\w*|اتصل|كلم|ابعث|أرسل)\D{0,25}(?<!\d)(?!(?:19|20)\d\d\b)(\d{4,13})(?=\s|$|[.,;:!?])",
    re.IGNORECASE,
)
_URGENT = [
    # French
    "urgent", "immédiatement", "immediatement", "sous 24", "sous 48", "dernier rappel",
    "bloqué", "bloque", "suspendu", "expire", "dernier délai", "aujourd'hui", "vite",
    "action requise", "payez", "régularisez", "regularisez", "gagné", "gagnant",
    # English
    "immediately", "within 24", "blocked", "suspended", "final notice", "act now",
    "verify your", "you have won", "winner", "last chance", "expires",
    # Arabic
    "عاجل", "فورا", "فوراً", "حسابك", "موقوف", "تعليق", "ربحت", "آخر أجل",
]  # fmt: skip


# Endings and Arabic prefixes allowed around a whole word: "gagné(e)(s)", "gagnez", "الرمز".
_AR_PREFIX = r"[وف]?(?:ال|بال|لل|كال|[بكل])?"
_AR_SUFFIX = r"(?:كم|ك|ي?(?:نا|ها|ه)|ي|ات|ة|ين|وا|م)?"


def has_word(text: str, word: str) -> bool:
    """[word] is in [text] as whole words: "won" is not in "won't", nor "fee" in "coffee"."""
    word = word.strip()
    if word[-1].isdigit():  # "sous 24" is also in "sous 24h".
        pattern = rf"(?<!\w){re.escape(word)}(?!\d)"
    elif "\u0600" <= word[0] <= "\u06ff":
        pattern = rf"(?<!\w){_AR_PREFIX}{re.escape(word)}{_AR_SUFFIX}(?!\w)"
    else:
        pattern = rf"(?<!\w){re.escape(word)}(?:e?s?|[zr])(?!\w|['’]\w)"
    return re.search(pattern, text) is not None


def _same_link(link: str) -> str:
    """Only the scheme and host ignore case: bit.ly/Abc and bit.ly/aBC are two links."""
    return re.sub(
        r"^(?:https?://)?[^/?#\\]*", lambda m: m.group(0).lower(), link, flags=re.IGNORECASE
    )


class ClueExtractor:
    def extract(self, text: str, source_app: str | None = None) -> Clues:
        items: list[Clue] = []

        def blank(match: re.Match[str]) -> str:
            return " " * len(match.group(0))  # Same length, so positions stay right.

        # Full links first: "http://poste.tn@evil.top" holds what looks like an e-mail.
        without_urls = _URL.sub(blank, text)
        matches = [*_URL.finditer(text), *_BARE_LINK.finditer(_EMAIL.sub(blank, without_urls))]
        seen: set[str] = set()
        for match in sorted(matches, key=lambda m: m.start()):
            link = match.group(0).rstrip(".,;:!?)]}")
            if (key := _same_link(link)) not in seen:
                seen.add(key)
                items.append(Clue(ClueType.LINK, link))
        for match in _EMAIL.finditer(without_urls):
            items.append(Clue(ClueType.SENDER, match.group(0)))
        if source_app:
            items.append(Clue(ClueType.SENDER, source_app))
        for match in _AMOUNT.finditer(text):
            items.append(Clue(ClueType.AMOUNT, match.group(0).strip()))
        for match in _PHONE.finditer(text):
            items.append(Clue(ClueType.PHONE, match.group(0)))
        for match in _SHORT_PHONE.finditer(text):
            items.append(Clue(ClueType.PHONE, match.group(1)))
        lowered = text.lower()
        for word in _URGENT:
            if has_word(lowered, word):
                items.append(Clue(ClueType.URGENT_WORD, word))
        return Clues(items)
