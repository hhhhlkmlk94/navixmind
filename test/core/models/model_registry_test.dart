import 'package:flutter_test/flutter_test.dart';
import 'package:navixmind/core/models/model_registry.dart';

void main() {
  tearDown(() {
    for (final model in ModelRegistry.offlineModels.toList()) {
      ModelRegistry.unregisterImported(model.id);
    }
  });

  test('cloud model names are supplied by the selected API endpoint', () {
    expect(ModelRegistry.allModels, isEmpty);
    expect(ModelRegistry.offlineModels, isEmpty);
  });

  test('cloud selection is represented by an empty preference', () {
    expect(ModelRegistry.getById(''), isNull);
    expect(ModelRegistry.getById('gateway/custom-model'), isNull);
  });

  test('registers and removes an arbitrary imported GGUF model', () {
    final model = ModelInfo(
      id: 'imported-test-id',
      displayName: 'my-private-model.gguf',
      description: 'GGUF test model',
      provider: ModelProvider.offline,
      filePath: '/models/my-private-model.gguf',
      estimatedSizeBytes: 2048,
    );
    ModelRegistry.registerImported(model);
    expect(ModelRegistry.getById(model.id), same(model));
    expect(ModelRegistry.offlineModels, [model]);
    ModelRegistry.unregisterImported(model.id);
    expect(ModelRegistry.getById(model.id), isNull);
  });
}
