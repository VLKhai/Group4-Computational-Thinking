import anthropic
import httpx2
import pytest

from finance_assistant import llm


@pytest.fixture(autouse=True)
def no_env_file(monkeypatch, tmp_path):
    monkeypatch.setattr(llm, "ENV_FILE", tmp_path / ".env")
    for name in ("LLM_PROVIDER", "LLM_API_KEY", "LLM_MODEL", "LLM_TIMEOUT_SECONDS"):
        monkeypatch.delenv(name, raising=False)


def use_fake_api(monkeypatch, status):
    """Serve the client from a fake transport so no test touches the network."""
    transport = httpx2.MockTransport(lambda request: httpx2.Response(status, json={
        "id": "msg_1", "type": "message", "role": "assistant", "model": "m",
        "content": [{"type": "text", "text": "OK"}], "stop_reason": "end_turn",
        "stop_sequence": None, "usage": {"input_tokens": 1, "output_tokens": 1},
    }))
    monkeypatch.setattr(llm, "make_client", lambda s: anthropic.Anthropic(
        api_key=s.api_key, max_retries=0, http_client=httpx2.Client(transport=transport),
    ))
    monkeypatch.setenv("LLM_API_KEY", "test-key")


def test_defaults_when_only_the_key_is_set(monkeypatch):
    monkeypatch.setenv("LLM_API_KEY", "test-key")
    settings = llm.load_settings()
    assert settings.model == llm.DEFAULT_MODEL
    assert settings.timeout_seconds == llm.DEFAULT_TIMEOUT_SECONDS


def test_settings_read_the_environment(monkeypatch):
    monkeypatch.setenv("LLM_API_KEY", "test-key")
    monkeypatch.setenv("LLM_MODEL", "other-model")
    monkeypatch.setenv("LLM_TIMEOUT_SECONDS", "5")
    settings = llm.load_settings()
    assert (settings.model, settings.timeout_seconds) == ("other-model", 5.0)


def test_settings_read_the_env_file(monkeypatch, tmp_path):
    env_file = tmp_path / "custom.env"
    env_file.write_text("LLM_API_KEY=from-file\n", encoding="utf-8")
    monkeypatch.setattr(llm, "ENV_FILE", env_file)
    assert llm.load_settings().api_key == "from-file"
    monkeypatch.delenv("LLM_API_KEY")


def test_missing_key_is_reported_without_calling_the_api():
    with pytest.raises(llm.LLMNotConfigured):
        llm.load_settings()
    assert llm.check().startswith("NOT CONFIGURED")


def test_unsupported_provider_is_rejected(monkeypatch):
    monkeypatch.setenv("LLM_PROVIDER", "other")
    monkeypatch.setenv("LLM_API_KEY", "test-key")
    with pytest.raises(llm.LLMNotConfigured):
        llm.load_settings()


@pytest.mark.parametrize("status, expected", [
    (200, "OK"),
    (401, "FAILED: the API key"),
    (404, "FAILED: model"),
    (429, "FAILED: rate limit"),
    (500, "FAILED: API error 500"),
])
def test_check_explains_each_outcome(monkeypatch, status, expected):
    use_fake_api(monkeypatch, status)
    assert llm.check().startswith(expected)


def test_check_never_prints_the_key(monkeypatch):
    use_fake_api(monkeypatch, 401)
    assert "test-key" not in llm.check()
