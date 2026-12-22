"""Fake external services: no test ever calls Google, VirusTotal or RDAP for real."""

import base64
import json
from dataclasses import dataclass, field

import httpx

from phishguard_server.analysis import AnalysisPipeline
from phishguard_server.config import Settings


@dataclass
class FakeWeb:
    listed: set[str] = field(default_factory=set)  # Hosts Safe Browsing flags.
    vt_malicious: dict[str, int] = field(default_factory=dict)  # Host -> engines flagging it.
    created: dict[str, str] = field(default_factory=dict)  # Domain -> ISO registration date.
    fail: set[str] = field(default_factory=set)  # "safebrowsing", "virustotal", "rdap", "llm".
    llm_reply: dict | str | None = None  # What the fake AI answers (dict = JSON object).
    llm_prompts: list[str] = field(default_factory=list)
    busy_models: set[str] = field(default_factory=set)  # Gemini models answering 503.
    model_p: float | str = 0.02  # What the decision model answers (a str = a broken answer).
    model_texts: list[str] = field(default_factory=list)  # Texts the decision model received.
    model_auth: str = ""  # Authorization header the Gradio Space received.
    calls: list[str] = field(default_factory=list)

    def handler(self, request: httpx.Request) -> httpx.Response:
        host = request.url.host
        if "safebrowsing" in host:
            self.calls.append("safebrowsing")
            if "safebrowsing" in self.fail:
                raise httpx.ConnectTimeout("timeout")
            url = json.loads(request.content)["threatInfo"]["threatEntries"][0]["url"]
            hit = any(h in url for h in self.listed)
            body = {"matches": [{"threatType": "SOCIAL_ENGINEERING"}]} if hit else {}
            return httpx.Response(200, json=body)
        if "virustotal" in host:
            self.calls.append("virustotal")
            if "virustotal" in self.fail:
                return httpx.Response(429, json={})
            url_id = request.url.path.rsplit("/", 1)[-1]
            url = base64.urlsafe_b64decode(url_id + "=" * (-len(url_id) % 4)).decode()
            for flagged, count in self.vt_malicious.items():
                if flagged in url:
                    stats = {"malicious": count, "suspicious": 0, "harmless": 60, "undetected": 20}
                    return httpx.Response(
                        200, json={"data": {"attributes": {"last_analysis_stats": stats}}}
                    )
            return httpx.Response(404, json={})
        if "rdap" in host:
            self.calls.append("rdap")
            if "rdap" in self.fail:
                return httpx.Response(503)
            domain = request.url.path.rsplit("/", 1)[-1]
            if domain not in self.created:
                return httpx.Response(404)
            events = [{"eventAction": "registration", "eventDate": self.created[domain]}]
            return httpx.Response(200, json={"events": events})
        if host == "gradio.test":  # A ZeroGPU Space, through the Gradio API.
            self.calls.append("model")
            if "model" in self.fail:
                return httpx.Response(200, text="event: error\ndata: null\n\n")
            if request.method == "POST":
                self.model_texts.append(json.loads(request.content)["data"][0])
                self.model_auth = request.headers.get("authorization", "")
                return httpx.Response(200, json={"event_id": "e1"})
            answer = {"scam_probability": self.model_p, "model_version": "v-test"}
            return httpx.Response(200, text=f"event: complete\ndata: {json.dumps([answer])}\n\n")
        if host == "decision.test":
            self.calls.append("model")
            if "model" in self.fail:
                return httpx.Response(503)
            self.model_texts.append(json.loads(request.content)["text"])
            return httpx.Response(
                200, json={"scam_probability": self.model_p, "model_version": "v-test"}
            )
        if "generativelanguage" in host:
            self.calls.append("llm")
            model = request.url.path.split("/models/")[-1].split(":")[0]
            if model in self.busy_models:
                return httpx.Response(503, json={"error": {"message": "The model is overloaded."}})
            self.llm_prompts.append(request.content.decode())
            if "llm" in self.fail or self.llm_reply is None:
                return httpx.Response(503)
            reply = (
                self.llm_reply if isinstance(self.llm_reply, str) else json.dumps(self.llm_reply)
            )
            body = {"candidates": [{"content": {"parts": [{"text": reply}]}}]}
            return httpx.Response(200, json=body)
        return httpx.Response(500)


def pipeline(
    web: FakeWeb, keys: bool = True, llm: bool = False, model: bool = False
) -> AnalysisPipeline:
    settings = Settings(
        safe_browsing_key="test" if keys else "",
        virustotal_key="test" if keys else "",
        llm_provider="gemini",
        llm_api_key="test" if llm else "",
        decision_model_url="https://decision.test" if model else "",
        decision_languages="en,fr,ar",
    )
    http = httpx.AsyncClient(transport=httpx.MockTransport(web.handler))
    return AnalysisPipeline(settings, http)
