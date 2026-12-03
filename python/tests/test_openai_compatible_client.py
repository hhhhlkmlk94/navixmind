import json

from navixmind.agent import OpenAICompatibleClient


class _Response:
    status_code = 200
    headers = {}

    def json(self):
        return {
            "choices": [{"message": {"content": "done", "tool_calls": [{
                "id": "call_1",
                "function": {"name": "python_execute", "arguments": '{"code":"print(1)"}'},
            }]}}],
            "usage": {"prompt_tokens": 12, "completion_tokens": 4},
        }


def test_openai_compatible_response_is_converted_to_agent_format(monkeypatch):
    captured = {}

    def fake_post(url, **kwargs):
        captured["url"] = url
        captured.update(kwargs)
        return _Response()

    monkeypatch.setattr("navixmind.agent.requests.post", fake_post)
    client = OpenAICompatibleClient("secret", "https://example.test/v1", "model-x")
    result = client.create_message(
        [{"role": "user", "content": "run it"}],
        tools=[{"name": "python_execute", "description": "run", "input_schema": {"type": "object"}}],
    )

    assert captured["url"] == "https://example.test/v1/chat/completions"
    assert captured["headers"]["Authorization"] == "Bearer secret"
    assert captured["json"]["model"] == "model-x"
    assert result["stop_reason"] == "tool_use"
    assert result["content"][1]["input"] == {"code": "print(1)"}
    assert result["usage"] == {"input_tokens": 12, "output_tokens": 4}


def test_tool_results_are_sent_in_openai_tool_message_shape(monkeypatch):
    captured = {}
    monkeypatch.setattr("navixmind.agent.requests.post", lambda url, **kwargs: (captured.update(kwargs) or _Response()))
    client = OpenAICompatibleClient("secret", "https://example.test/v1/chat/completions", "model-x")
    client.create_message([
        {"role": "assistant", "content": [{"type": "tool_use", "id": "call_1", "name": "python_execute", "input": {"code": "print(1)"}}]},
        {"role": "user", "content": [{"type": "tool_result", "tool_use_id": "call_1", "content": "1"}]},
    ])
    messages = captured["json"]["messages"]
    assert messages[1]["tool_calls"][0]["id"] == "call_1"
    assert messages[2] == {"role": "tool", "tool_call_id": "call_1", "content": "1"}


def test_cloud_config_selects_explicit_model_and_provider():
    from navixmind.agent import set_api_config, _api_config

    set_api_config("openai_compatible", "https://gateway.example/v1/", "custom-model")
    assert _api_config == {
        "provider": "openai_compatible",
        "base_url": "https://gateway.example/v1",
        "model": "custom-model",
    }
    set_api_config("anthropic", "", "")
