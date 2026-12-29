"""Shared provider metadata for the CLI and the macOS app bridge.

This module is intentionally dependency-light: it imports only the provider
registries and model catalog, not any CLI prompt framework. The macOS app talks
to it through :mod:`securityanalysisagents.macos_bridge`.
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from typing import Any

from .llm_clients.api_key_env import get_api_key_env
from .llm_clients.model_catalog import MODEL_OPTIONS


@dataclass(frozen=True)
class ProviderField:
    """A provider-specific form field rendered by the macOS app."""

    id: str
    label: str
    placeholder: str = ""
    required: bool = False
    kind: str = "text"  # text | url | secure
    target: str = "env"  # env | request
    env: str | None = None
    default: str | None = None


@dataclass(frozen=True)
class ProviderProfile:
    id: str
    name: str
    vendor: str
    kind: str  # local | cloud | compatible
    summary: str
    requires_key: bool = True
    key_optional: bool = False
    key_env: str | None = None
    key_url: str | None = None
    key_label: str | None = None
    key_hint: str | None = None
    default_base_url: str | None = None
    base_url_env: str | None = None
    requires_base_url: bool = False
    supports_custom_model: bool = True
    fields: tuple[ProviderField, ...] = ()
    cli_visible: bool = True
    cli_name: str | None = None
    cli_base_url: str | None = None


def _base_url_field(required: bool, placeholder: str) -> ProviderField:
    return ProviderField(
        id="base_url",
        label="Base URL",
        placeholder=placeholder,
        required=required,
        kind="url",
        target="request",
    )


PROVIDER_PROFILES: tuple[ProviderProfile, ...] = (
    ProviderProfile(
        id="ollama",
        name="Ollama · Local",
        vendor="Ollama",
        kind="local",
        summary="Private inference on this Mac. Nothing leaves the machine.",
        requires_key=False,
        key_optional=True,
        default_base_url="http://localhost:11434/v1",
        base_url_env="OLLAMA_BASE_URL",
        supports_custom_model=True,
        fields=(_base_url_field(False, "http://localhost:11434/v1"),),
        cli_name="Ollama",
    ),
    ProviderProfile(
        id="ollama_cloud",
        name="Ollama · Cloud",
        vendor="Ollama",
        kind="cloud",
        summary="Large hosted models through your Ollama account.",
        key_env="OLLAMA_API_KEY",
        key_url="https://ollama.com/settings/keys",
        key_label="Ollama API key",
        key_hint="from ollama.com/settings/keys",
        default_base_url="https://ollama.com/v1",
        cli_name="Ollama Cloud (ollama.com)",
    ),
    ProviderProfile(
        id="google",
        name="Google Gemini",
        vendor="Google",
        kind="cloud",
        summary="Gemini models with native Google tool and thinking support.",
        key_env="GOOGLE_API_KEY",
        key_url="https://aistudio.google.com/app/apikey",
        key_label="Google API key",
        key_hint="from Google AI Studio",
        cli_name="Google",
    ),
    ProviderProfile(
        id="openai",
        name="OpenAI",
        vendor="OpenAI",
        kind="cloud",
        summary="GPT models with strong tool use and reasoning.",
        key_env="OPENAI_API_KEY",
        key_url="https://platform.openai.com/api-keys",
        key_label="OpenAI API key",
        key_hint="starts with sk-",
        default_base_url="https://api.openai.com/v1",
    ),
    ProviderProfile(
        id="anthropic",
        name="Anthropic Claude",
        vendor="Anthropic",
        kind="cloud",
        summary="Thoughtful analysis and long-form synthesis.",
        key_env="ANTHROPIC_API_KEY",
        key_url="https://console.anthropic.com/settings/keys",
        key_label="Anthropic API key",
        key_hint="starts with sk-ant-",
        default_base_url="https://api.anthropic.com/",
    ),
    ProviderProfile(
        id="xai",
        name="xAI Grok",
        vendor="xAI",
        kind="cloud",
        summary="Fast, tool-capable reasoning from xAI.",
        key_env="XAI_API_KEY",
        key_url="https://console.x.ai/",
        key_label="xAI API key",
        key_hint="starts with xai-",
        default_base_url="https://api.x.ai/v1",
    ),
    ProviderProfile(
        id="deepseek",
        name="DeepSeek",
        vendor="DeepSeek",
        kind="cloud",
        summary="DeepSeek V4 Flash and Pro models.",
        key_env="DEEPSEEK_API_KEY",
        key_url="https://platform.deepseek.com/api_keys",
        key_label="DeepSeek API key",
        default_base_url="https://api.deepseek.com",
    ),
    ProviderProfile(
        id="qwen",
        name="Qwen · International",
        vendor="Alibaba Cloud",
        kind="cloud",
        summary="Qwen models through the international DashScope endpoint.",
        key_env="DASHSCOPE_API_KEY",
        key_url="https://modelstudio.console.alibabacloud.com/?apiKey=1",
        key_label="DashScope API key",
        default_base_url="https://dashscope-intl.aliyuncs.com/compatible-mode/v1",
        cli_name="Qwen",
    ),
    ProviderProfile(
        id="qwen-cn",
        name="Qwen · China",
        vendor="Alibaba Cloud",
        kind="cloud",
        summary="Qwen models through the mainland-China DashScope endpoint.",
        key_env="DASHSCOPE_CN_API_KEY",
        key_url="https://bailian.console.aliyun.com/?apiKey=1",
        key_label="DashScope China API key",
        default_base_url="https://dashscope.aliyuncs.com/compatible-mode/v1",
        cli_visible=False,
    ),
    ProviderProfile(
        id="glm",
        name="GLM · Z.AI International",
        vendor="Z.AI",
        kind="cloud",
        summary="GLM models through the Z.AI international endpoint.",
        key_env="ZHIPU_API_KEY",
        key_url="https://z.ai/manage-apikey/apikey-list",
        key_label="Z.AI API key",
        default_base_url="https://api.z.ai/api/paas/v4/",
        cli_name="GLM",
        # Preserve the CLI's intermediate default before its region prompt.
        cli_base_url="https://open.bigmodel.cn/api/paas/v4/",
    ),
    ProviderProfile(
        id="glm-cn",
        name="GLM · BigModel China",
        vendor="Zhipu AI",
        kind="cloud",
        summary="GLM models through the mainland-China BigModel endpoint.",
        key_env="ZHIPU_CN_API_KEY",
        key_url="https://open.bigmodel.cn/usercenter/apikeys",
        key_label="BigModel API key",
        default_base_url="https://open.bigmodel.cn/api/paas/v4/",
        cli_visible=False,
    ),
    ProviderProfile(
        id="minimax",
        name="MiniMax · Global",
        vendor="MiniMax",
        kind="cloud",
        summary="MiniMax models through the global endpoint.",
        key_env="MINIMAX_API_KEY",
        key_url="https://platform.minimax.io/user-center/basic-information/interface-key",
        key_label="MiniMax API key",
        default_base_url="https://api.minimax.io/v1",
        cli_name="MiniMax",
    ),
    ProviderProfile(
        id="minimax-cn",
        name="MiniMax · China",
        vendor="MiniMax",
        kind="cloud",
        summary="MiniMax models through the mainland-China endpoint.",
        key_env="MINIMAX_CN_API_KEY",
        key_url="https://platform.minimaxi.com/user-center/basic-information/interface-key",
        key_label="MiniMax China API key",
        default_base_url="https://api.minimaxi.com/v1",
        cli_visible=False,
    ),
    ProviderProfile(
        id="openrouter",
        name="OpenRouter",
        vendor="OpenRouter",
        kind="cloud",
        summary="Many hosted models behind one API, including dynamic listings.",
        key_env="OPENROUTER_API_KEY",
        key_url="https://openrouter.ai/keys",
        key_label="OpenRouter API key",
        default_base_url="https://openrouter.ai/api/v1",
        supports_custom_model=True,
    ),
    ProviderProfile(
        id="mistral",
        name="Mistral",
        vendor="Mistral AI",
        kind="cloud",
        summary="Hosted Mistral models; enter the model ID your account serves.",
        key_env="MISTRAL_API_KEY",
        key_url="https://console.mistral.ai/api-keys",
        key_label="Mistral API key",
        default_base_url="https://api.mistral.ai/v1",
    ),
    ProviderProfile(
        id="kimi",
        name="Kimi · Moonshot",
        vendor="Moonshot AI",
        kind="cloud",
        summary="Hosted Kimi models through the Moonshot endpoint.",
        key_env="MOONSHOT_API_KEY",
        key_url="https://platform.moonshot.ai/console/api-keys",
        key_label="Moonshot API key",
        default_base_url="https://api.moonshot.ai/v1",
        cli_name="Kimi (Moonshot)",
    ),
    ProviderProfile(
        id="groq",
        name="Groq",
        vendor="Groq",
        kind="cloud",
        summary="Low-latency hosted models through Groq.",
        key_env="GROQ_API_KEY",
        key_url="https://console.groq.com/keys",
        key_label="Groq API key",
        default_base_url="https://api.groq.com/openai/v1",
    ),
    ProviderProfile(
        id="nvidia",
        name="NVIDIA NIM",
        vendor="NVIDIA",
        kind="cloud",
        summary="Hosted NVIDIA NIM models.",
        key_env="NVIDIA_API_KEY",
        key_url="https://build.nvidia.com/settings/api-keys",
        key_label="NVIDIA API key",
        default_base_url="https://integrate.api.nvidia.com/v1",
    ),
    ProviderProfile(
        id="azure",
        name="Azure OpenAI",
        vendor="Microsoft Azure",
        kind="cloud",
        summary="Azure OpenAI deployments; configure endpoint, deployment and API version.",
        key_env="AZURE_OPENAI_API_KEY",
        key_url="https://portal.azure.com/",
        key_label="Azure OpenAI API key",
        fields=(
            ProviderField(
                id="endpoint",
                label="Azure endpoint",
                placeholder="https://<resource>.openai.azure.com/",
                required=True,
                kind="url",
                env="AZURE_OPENAI_ENDPOINT",
            ),
            ProviderField(
                id="deployment",
                label="Deployment name",
                placeholder="my-deployment",
                env="AZURE_OPENAI_DEPLOYMENT_NAME",
            ),
            ProviderField(
                id="api_version",
                label="API version",
                placeholder="2025-03-01-preview",
                required=True,
                env="OPENAI_API_VERSION",
            ),
        ),
    ),
    ProviderProfile(
        id="bedrock",
        name="Amazon Bedrock",
        vendor="Amazon Web Services",
        kind="cloud",
        summary="Bedrock Converse models via AWS credentials or a bearer token.",
        requires_key=False,
        key_optional=True,
        key_env="AWS_BEARER_TOKEN_BEDROCK",
        key_url="https://console.aws.amazon.com/iam/home#/security_credentials",
        key_label="Bedrock API key (optional)",
        key_hint="or use the AWS credential chain",
        fields=(
            ProviderField(
                id="region",
                label="AWS region",
                placeholder="us-west-2",
                env="AWS_DEFAULT_REGION",
                default="us-west-2",
            ),
            ProviderField(
                id="profile",
                label="AWS profile (optional)",
                placeholder="default",
                env="AWS_PROFILE",
            ),
        ),
        cli_name="Amazon Bedrock",
    ),
    ProviderProfile(
        id="openai_compatible",
        name="OpenAI-compatible",
        vendor="Custom",
        kind="compatible",
        summary="vLLM, LM Studio, llama.cpp, or a custom OpenAI-compatible relay.",
        requires_key=False,
        key_optional=True,
        key_env="OPENAI_COMPATIBLE_API_KEY",
        key_label="API key (optional)",
        requires_base_url=True,
        fields=(_base_url_field(True, "http://localhost:8000/v1"),),
        cli_name="OpenAI-compatible (vLLM, LM Studio, llama.cpp, custom relay)",
    ),
)

PROVIDER_BY_ID: dict[str, ProviderProfile] = {p.id: p for p in PROVIDER_PROFILES}


def _is_suitable_chat_model(entry: dict[str, Any]) -> bool:
    """Keep models that can drive the tool-using agent graph.

    Ollama's API reports capabilities for current servers. Older local
    servers omit the field; those entries are kept unless the model is a
    remote/cloud proxy. Embedding and routing-only models are excluded.
    """
    capabilities = set(entry.get("capabilities") or [])
    return not capabilities or {"completion", "tools"} <= capabilities


def ollama_local_models_from_tags(payload: dict[str, Any]) -> list[str]:
    """Return installed local chat models, excluding cloud proxies and embeddings."""
    result: list[str] = []
    for entry in payload.get("models", []):
        if not isinstance(entry, dict):
            continue
        name = entry.get("name") or entry.get("model")
        if not isinstance(name, str) or not name:
            continue
        if entry.get("remote_host") or "cloud" in name.lower():
            continue
        if not _is_suitable_chat_model(entry):
            continue
        result.append(name)
    return result


def ollama_cloud_models_from_tags(payload: dict[str, Any]) -> list[tuple[str, str]]:
    """Return tool-capable Ollama Cloud models as (display label, model ID)."""
    names: set[str] = set()
    for entry in payload.get("models", []):
        if not isinstance(entry, dict):
            continue
        name = entry.get("name") or entry.get("model")
        if not isinstance(name, str) or not name:
            continue
        # The public Cloud catalog always reports capabilities; require an
        # explicit completion+tool signal so routing/vision-only entries such
        # as clef are not offered to the analysis graph.
        capabilities = set(entry.get("capabilities") or [])
        if not {"completion", "tools"} <= capabilities:
            continue
        names.add(name)
    preferred = ["deepseek-v4.1-flash", "gpt-oss:120b", "gemma4:31b"]
    ordered = [name for name in preferred if name in names]
    ordered.extend(sorted(names - set(ordered)))
    return [(name, name) for name in ordered]


def cli_provider_entries() -> list[tuple[str, str, str | None]]:
    """Return the CLI dropdown's (display name, provider key, default URL) rows."""
    entries: list[tuple[str, str, str | None]] = []
    for profile in PROVIDER_PROFILES:
        if not profile.cli_visible:
            continue
        url = profile.cli_base_url if profile.cli_base_url is not None else profile.default_base_url
        if profile.id == "ollama":
            url = os.environ.get("OLLAMA_BASE_URL") or url
        entries.append((profile.cli_name or profile.name, profile.id, url))
    return entries


def _model_entries(provider_id: str, mode: str) -> tuple[list[dict[str, str]], bool]:
    options = MODEL_OPTIONS.get(provider_id, {}).get(mode, [])
    entries: list[dict[str, str]] = []
    supports_custom = False
    for label, value in options:
        if value == "custom":
            supports_custom = True
            continue
        entries.append({"label": label, "value": value})
    return entries, supports_custom


def _key_env(profile: ProviderProfile) -> str | None:
    if profile.key_env is not None:
        return profile.key_env
    return get_api_key_env(profile.id)


def provider_catalog() -> dict[str, Any]:
    """Return the JSON-serializable catalog consumed by the macOS bridge."""
    providers: list[dict[str, Any]] = []
    for profile in PROVIDER_PROFILES:
        quick, quick_custom = _model_entries(profile.id, "quick")
        deep, deep_custom = _model_entries(profile.id, "deep")
        key_env = _key_env(profile)
        default_base_url = profile.default_base_url
        if profile.id == "ollama":
            default_base_url = os.environ.get("OLLAMA_BASE_URL") or default_base_url
        providers.append(
            {
                "id": profile.id,
                "name": profile.name,
                "vendor": profile.vendor,
                "kind": profile.kind,
                "summary": profile.summary,
                "requiresKey": profile.requires_key,
                "keyOptional": profile.key_optional,
                "keyEnv": key_env,
                "keyURL": profile.key_url,
                "keyLabel": profile.key_label or "API key",
                "keyHint": profile.key_hint or "",
                "keyAvailable": bool(os.environ.get(key_env)) if key_env else True,
                "defaultBaseURL": default_base_url,
                "baseURLEnv": profile.base_url_env,
                "requiresBaseURL": profile.requires_base_url,
                "supportsCustomModel": profile.supports_custom_model or quick_custom or deep_custom,
                "models": {"quick": quick, "deep": deep},
                "defaultQuickModel": quick[0]["value"] if quick else "",
                "defaultDeepModel": deep[0]["value"] if deep else "",
                "fields": [
                    {
                        "id": field.id,
                        "label": field.label,
                        "placeholder": field.placeholder,
                        "required": field.required,
                        "kind": field.kind,
                        "target": field.target,
                        "env": field.env,
                        "default": field.default,
                    }
                    for field in profile.fields
                ],
            }
        )
    return {
        "schemaVersion": 1,
        "providers": providers,
        "defaults": {
            "provider": "ollama",
            "quickModel": "",
            "deepModel": "",
            "researchDepth": 1,
            "outputLanguage": "English",
            "checkpoint": False,
        },
        "languages": [
            "English",
            "Chinese",
            "Japanese",
            "Korean",
            "Hindi",
            "Spanish",
            "Portuguese",
            "French",
            "German",
            "Arabic",
            "Russian",
        ],
        "analysts": [
            {"id": "market", "name": "Market Analyst"},
            {"id": "social", "name": "Sentiment Analyst"},
            {"id": "news", "name": "News Analyst"},
            {"id": "fundamentals", "name": "Fundamentals Analyst"},
        ],
        "depthOptions": [
            {"label": "Shallow", "value": 1},
            {"label": "Medium", "value": 3},
            {"label": "Deep", "value": 5},
        ],
    }
