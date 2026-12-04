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


def test_streaming_client_emits_deltas_and_collects_tool_call(monkeypatch):
    from navixmind.agent import set_api_config

    class StreamResponse:
        status_code = 200
        headers = {"content-type": "text/event-stream"}
        closed = False

        def iter_lines(self, decode_unicode=True):
            yield 'data: {"choices":[{"delta":{"content":"hello "}}]}'
            yield 'data: {"choices":[{"delta":{"content":"world"}}]}'
            yield 'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call-x","function":{"name":"python_execute","arguments":"{\\"code\\":\\"print(1)\\"}"}}]},"finish_reason":"tool_calls"}]} '
            yield 'data: [DONE]'

        def close(self):
            self.closed = True

    response = StreamResponse()
    emitted = []
    monkeypatch.setattr('navixmind.agent.requests.post', lambda *a, **kw: response)
    monkeypatch.setattr('navixmind.agent.get_bridge', lambda: type('Bridge', (), {
        'stream_delta': lambda self, stream_id, text, action='append': emitted.append((stream_id, text, action)),
    })())
    client = OpenAICompatibleClient('key', 'https://example.test/v1', 'model')
    result = client.create_message(
        [{'role': 'user', 'content': 'go'}], stream_id='stream-1', tools=[{'name': 'python_execute'}]
    )
    assert ''.join(text for stream_id, text, action in emitted if action == 'append') == 'hello world'
    assert result['stop_reason'] == 'tool_use'
    assert result['content'][-1]['name'] == 'python_execute'
    assert result['content'][-1]['input'] == {'code': 'print(1)'}
    assert response.closed


def test_streaming_client_decodes_utf8_even_if_gateway_declares_latin1(monkeypatch):
    class ByteStreamResponse:
        status_code = 200
        # Some gateways omit charset or incorrectly label SSE as Latin-1.
        headers = {"content-type": "text/event-stream; charset=iso-8859-1"}

        def __init__(self):
            self.closed = False

        def iter_lines(self, decode_unicode=False):
            assert decode_unicode is False
            # These bytes are UTF-8 Chinese text, despite the conflicting header.
            yield 'data: {"choices":[{"delta":{"content":"你好！有什么可以帮你？"}}]}'.encode('utf-8')
            yield b'data: [DONE]'

        def close(self):
            self.closed = True

    response = ByteStreamResponse()
    emitted = []
    monkeypatch.setattr('navixmind.agent.requests.post', lambda *a, **kw: response)
    monkeypatch.setattr('navixmind.agent.get_bridge', lambda: type('Bridge', (), {
        'stream_delta': lambda self, stream_id, text, action='append': emitted.append((stream_id, text, action)),
    })())
    client = OpenAICompatibleClient('key', 'https://example.test/v1', 'model')

    result = client.create_message(
        [{'role': 'user', 'content': '你好'}], stream_id='utf8-stream'
    )

    expected = '你好！有什么可以帮你？'
    assert ''.join(text for _, text, action in emitted if action == 'append') == expected
    assert result['content'] == [{'type': 'text', 'text': expected}]
    assert response.closed


def test_cloud_config_selects_explicit_model():
    from navixmind.agent import set_api_config, _api_config

    set_api_config("https://gateway.example/v1/", "custom-model")
    assert _api_config == {
        "base_url": "https://gateway.example/v1",
        "model": "custom-model",
    }
    set_api_config("", "")
