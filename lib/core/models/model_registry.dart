/// Model registry for cloud and offline (on-device) models.
///
/// Offline models are user-imported GGUF files loaded by llama.cpp.

enum ModelProvider { cloud, offline }

enum ModelAvailability { checking, ready, missing, error }

class ModelInfo {
  final String id;
  final String displayName;
  final String description;
  final ModelProvider provider;
  final String? filePath;
  final int? estimatedSizeBytes;
  final String? apiModelId;
  final bool isResearchOnly;
  final String? licenseName;

  const ModelInfo({
    required this.id,
    required this.displayName,
    required this.description,
    required this.provider,
    this.filePath,
    this.estimatedSizeBytes,
    this.apiModelId,
    this.isResearchOnly = false,
    this.licenseName,
  });

  bool get isOffline => provider == ModelProvider.offline;
  bool get isCloud => provider == ModelProvider.cloud;
}

class OfflineModelState {
  final String modelId;
  ModelAvailability availability;
  int? diskUsageBytes;
  String? errorMessage;

  OfflineModelState({
    required this.modelId,
    this.availability = ModelAvailability.missing,
    this.diskUsageBytes,
    this.errorMessage,
  });

  /// Human-readable disk usage (e.g. "412 MB", "1.85 GB").
  String get diskUsageFormatted {
    if (diskUsageBytes == null) return '';
    final bytes = diskUsageBytes!;
    if (bytes >= 1024 * 1024 * 1024) {
      final gb = bytes / (1024 * 1024 * 1024);
      return '${gb.toStringAsFixed(2)} GB';
    }
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(0)} MB';
  }

  OfflineModelState copyWith({
    ModelAvailability? availability,
    int? diskUsageBytes,
    String? errorMessage,
  }) {
    return OfflineModelState(
      modelId: modelId,
      availability: availability ?? this.availability,
      diskUsageBytes: diskUsageBytes ?? this.diskUsageBytes,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

class ModelRegistry {
  ModelRegistry._();

  static final Map<String, ModelInfo> _importedModels = {};

  // -- Cloud models --

  static const auto = ModelInfo(
    id: 'auto',
    displayName: 'Auto',
    description: 'Opus by default, Haiku when budget is low',
    provider: ModelProvider.cloud,
    apiModelId: 'auto',
  );

  static const opus = ModelInfo(
    id: 'opus',
    displayName: 'Opus',
    description: 'Best quality, highest cost',
    provider: ModelProvider.cloud,
    apiModelId: 'claude-opus-4-20250514',
  );

  static const sonnet = ModelInfo(
    id: 'sonnet',
    displayName: 'Sonnet',
    description: 'Good quality, moderate cost',
    provider: ModelProvider.cloud,
    apiModelId: 'claude-sonnet-4-5-20250929',
  );

  static const haiku = ModelInfo(
    id: 'haiku',
    displayName: 'Haiku',
    description: 'Faster, lower cost',
    provider: ModelProvider.cloud,
    apiModelId: 'claude-haiku-4-5-20251001',
  );

  static const cloudModels = [auto, opus, sonnet, haiku];

  // User-imported GGUF files. The registry intentionally has no built-in model
  // whitelist; llama.cpp determines architecture/backend compatibility at load.
  static List<ModelInfo> get offlineModels =>
      List.unmodifiable(_importedModels.values);

  static void registerImported(ModelInfo model) {
    if (!model.isOffline || model.filePath == null) {
      throw ArgumentError('Imported models need a local file path');
    }
    _importedModels[model.id] = model;
  }

  static void unregisterImported(String id) => _importedModels.remove(id);

  static List<ModelInfo> get allModels => [...cloudModels, ...offlineModels];

  /// Look up a model by its ID. Returns `null` if not found.
  static ModelInfo? getById(String id) {
    for (final model in allModels) {
      if (model.id == id) return model;
    }
    return null;
  }
}
