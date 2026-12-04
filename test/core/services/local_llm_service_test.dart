import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navixmind/core/models/model_registry.dart';
import 'package:navixmind/core/services/local_llm_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late LocalLLMService service;
  late Map<String, String> storage;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('gguf-test-');
    storage = {};
    service = LocalLLMService.forTesting(
      modelsDir: temp,
      getPersistedStates: () async => storage['index'],
      setPersistedStates: (value) async => storage['index'] = value,
    );
  });

  tearDown(() async {
    service.dispose();
    for (final model in ModelRegistry.offlineModels.toList()) {
      ModelRegistry.unregisterImported(model.id);
    }
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('explains insufficient device storage during import', () {
    const error = FileSystemException(
      'writeFrom failed',
      '/data/user/0/ai.navixmind/app_flutter/gguf_models/model.partial',
      OSError('No space left on device', 28),
    );
    final message = LocalLLMService.describeGgufImportError(error);
    expect(message, contains('可用空间不足'));
    expect(message, contains('清理'));
  });

  test('rejects invalid GGUF headers', () async {
    final file = File('${temp.path}/invalid.gguf');
    await file.writeAsBytes(List.filled(64, 0));
    await expectLater(service.importGgufFile(file), throwsFormatException);
    expect(ModelRegistry.offlineModels, isEmpty);
  });

  test('registers a validated GGUF already written to model storage', () async {
    final file = File('${temp.path}/source.gguf');
    await file.writeAsBytes([
      0x47, 0x47, 0x55, 0x46, ...List.filled(64, 1),
    ]);
    final model = await service.importGgufFile(file);
    expect(model.filePath, file.path);
    expect(await File(model.filePath!).exists(), isTrue);
    expect(service.modelStates[model.id]?.availability, ModelAvailability.ready);
  });

  test('restores imported model metadata across service instances', () async {
    final file = File('${temp.path}/resume.gguf');
    await file.writeAsBytes([0x47, 0x47, 0x55, 0x46, ...List.filled(32, 2)]);
    final model = await service.importGgufFile(file);
    final persisted = storage['index'];
    service.dispose();
    service = LocalLLMService.forTesting(
      modelsDir: temp,
      getPersistedStates: () async => persisted,
      setPersistedStates: (value) async => storage['index'] = value,
    );
    await service.initialize();
    expect(ModelRegistry.getById(model.id)?.filePath, model.filePath);
    expect(service.modelStates[model.id]?.availability, ModelAvailability.ready);
  });

  test('local inference delegates to llama and reports backend', () async {
    final file = File('${temp.path}/runtime.gguf');
    await file.writeAsBytes([0x47, 0x47, 0x55, 0x46, ...List.filled(32, 3)]);
    final imported = await service.importGgufFile(file);
    service.dispose();
    var loadCount = 0;
    service = LocalLLMService.forTesting(
      modelsDir: temp,
      getPersistedStates: () async => storage['index'],
      setPersistedStates: (value) async => storage['index'] = value,
      loadModelOverride: (_, __, backend) async {
        loadCount++;
        expect(backend, 'auto');
        return true;
      },
      generateOverride: (_, __, ___) async => jsonEncode({
        'stop_reason': 'end_turn',
        'content': [{'type': 'text', 'text': 'hello'}],
        'usage': {'input_tokens': 1, 'output_tokens': 1},
      }),
    );
    await service.initialize();
    await service.loadModel(imported.id);
    final response = jsonDecode(await service.generate('[{"role":"user","content":"Hi"}]'));
    expect(loadCount, 1);
    expect(response['content'][0]['text'], 'hello');
  });
}
