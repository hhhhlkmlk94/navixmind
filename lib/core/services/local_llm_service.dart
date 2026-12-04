import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/model_registry.dart';
import 'storage_service.dart';

enum ModelLoadState { unloaded, loading, loaded, generating, error }

/// User-owned GGUF model import and llama.cpp inference lifecycle.
class LocalLLMService {
  static final LocalLLMService instance = LocalLLMService._();
  static const _native = MethodChannel('ai.navixmind/llama');

  LocalLLMService._();

  @visibleForTesting
  static String describeGgufImportError(Object error) {
    if (error is FileSystemException &&
        (error.osError?.errorCode == 28 ||
            (error.message ?? '').toLowerCase().contains('no space left'))) {
      return '模型保存位置的可用空间不足，无法复制完整模型。此空间可能与手机显示的总剩余空间不同；请清理 NavixMind 的模型/缓存文件，或选择较小的 GGUF 模型后重试。';
    }
    if (error is FormatException) return error.message;
    return error.toString();
  }

  @visibleForTesting
  factory LocalLLMService.forTesting({
    required Directory modelsDir,
    required Future<String?> Function() getPersistedStates,
    required Future<void> Function(String) setPersistedStates,
    Future<bool> Function(String modelId, String modelPath, String mode)?
        loadModelOverride,
    Future<String> Function(
            String messagesJson, String? toolsJson, int maxTokens)?
        generateOverride,
    Future<void> Function()? unloadModelOverride,
  }) =>
      LocalLLMService._testing(
        modelsDir,
        getPersistedStates,
        setPersistedStates,
        loadModelOverride,
        generateOverride,
        unloadModelOverride,
      );

  LocalLLMService._testing(
    this._modelsDirOverride,
    this._getPersistedStatesOverride,
    this._setPersistedStatesOverride,
    this._loadModelOverride,
    this._generateOverride,
    this._unloadModelOverride,
  );

  Directory? _modelsDirOverride;
  Future<String?> Function()? _getPersistedStatesOverride;
  Future<void> Function(String)? _setPersistedStatesOverride;
  Future<bool> Function(String, String, String)? _loadModelOverride;
  Future<String> Function(String, String?, int)? _generateOverride;
  Future<void> Function()? _unloadModelOverride;
  final Map<String, OfflineModelState> _states = {};
  final Map<String, Map<String, dynamic>> _modelIndex = {};
  String? _loadedModelId;
  String? _activeBackend;
  double? _importProgress;
  String? _loadError;
  ModelLoadState _loadState = ModelLoadState.unloaded;
  final _stateController =
      StreamController<Map<String, OfflineModelState>>.broadcast();
  final _loadStateController = StreamController<ModelLoadState>.broadcast();
  final _backendController = StreamController<String?>.broadcast();

  Stream<Map<String, OfflineModelState>> get stateStream =>
      _stateController.stream;
  Stream<ModelLoadState> get loadStateStream => _loadStateController.stream;
  Stream<String?> get backendStream => _backendController.stream;
  Map<String, OfflineModelState> get modelStates => Map.unmodifiable(_states);
  ModelLoadState get loadState => _loadState;
  String? get loadError => _loadError;
  String? get loadedModelId => _loadedModelId;
  String? get activeBackend => _activeBackend;
  double? get importProgress => _importProgress;

  Future<Directory> getModelsDirectory() async {
    if (_modelsDirOverride != null) return _modelsDirOverride!;
    // Large model files belong in the app-specific external files volume,
    // rather than app_flutter's private data area. This remains scoped to the
    // app (no broad storage permission required) and is usually backed by the
    // device's user-visible storage quota.
    final externalDir = await getExternalStorageDirectory();
    if (externalDir != null) {
      return Directory('${externalDir.path}/gguf_models');
    }
    final appDir = await getApplicationDocumentsDirectory();
    return Directory('${appDir.path}/gguf_models');
  }

  Future<Directory> getModelDirectory(String modelId) async =>
      Directory('${(await getModelsDirectory()).path}/$modelId');

  Future<void> initialize() async {
    final persisted = await _getPersistedStates();
    if (persisted != null) {
      try {
        final decoded = jsonDecode(persisted) as Map<String, dynamic>;
        _modelIndex.addAll(decoded.map((key, value) => MapEntry(
              key,
              Map<String, dynamic>.from(value as Map),
            )));
        for (final entry in decoded.entries) {
          final info = _modelFromJson(
              entry.key, Map<String, dynamic>.from(entry.value as Map));
          if (info != null) ModelRegistry.registerImported(info);
        }
      } catch (error) {
        debugPrint('[LocalLLM] Invalid imported-model index: $error');
      }
    }

    _states.clear();
    for (final model in ModelRegistry.offlineModels) {
      final file = File(model.filePath!);
      final valid = await _isGguf(file);
      _states[model.id] = OfflineModelState(
        modelId: model.id,
        availability: valid ? ModelAvailability.ready : ModelAvailability.error,
        diskUsageBytes: valid ? await file.length() : null,
        errorMessage: valid ? null : 'GGUF file is missing or invalid',
      );
    }
    await _persistState();
    _emitState();
  }

  Future<ModelInfo?> importGguf() async {
    final picked = await FilePicker.platform.pickFiles(
      // Android's document provider rejects some custom extension filters.
      // Pick any file and validate its GGUF magic header below instead.
      type: FileType.any,
      allowMultiple: false,
      withData: false,
      withReadStream: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final selected = picked.files.single;
    final path = selected.path;
    if (path != null) return importGgufFile(File(path));
    final stream = selected.readStream;
    if (stream == null) {
      throw const FileSystemException(
        '无法读取所选文件，请将 GGUF 文件保存到设备后重试',
      );
    }
    return _importGgufStream(
      fileName: selected.name,
      stream: stream,
      size: selected.size,
    );
  }

  @visibleForTesting
  Future<ModelInfo> importGgufFile(File source) async {
    if (!await _isGguf(source)) {
      throw const FormatException(
          '所选文件不是有效的 GGUF 模型文件（文件头不匹配）');
    }
    return _importGgufStream(
      fileName: source.uri.pathSegments.last,
      stream: source.openRead(),
      size: await source.length(),
    );
  }

  Future<ModelInfo> _importGgufStream({
    required String fileName,
    required Stream<List<int>> stream,
    required int size,
  }) async {
    final directory = await getModelsDirectory();
    await directory.create(recursive: true);
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final id = 'gguf-${DateTime.now().microsecondsSinceEpoch}';
    final destination = File('${directory.path}/$id-$safeName');
    final temporary = File('${destination.path}.partial');
    try {
      await _copyStreamWithProgress(stream, temporary, size);
      if (!await _isGguf(temporary)) {
        throw const FormatException(
            '复制后的模型文件校验失败（GGUF 文件头不匹配）');
      }
      await temporary.rename(destination.path);
    } catch (_) {
      try {
        if (await temporary.exists()) await temporary.delete();
      } catch (cleanupError) {
        debugPrint('[LocalLLM] Could not remove partial GGUF file: $cleanupError');
      }
      rethrow;
    }
    final importedSize = await destination.length();
    final model = ModelInfo(
      id: id,
      displayName: fileName,
      description:
          'GGUF · ${(importedSize / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB',
      provider: ModelProvider.offline,
      filePath: destination.path,
      estimatedSizeBytes: importedSize,
    );
    ModelRegistry.registerImported(model);
    _modelIndex[id] = {
      'displayName': model.displayName,
      'description': model.description,
      'filePath': model.filePath,
    };
    _states[id] = OfflineModelState(
      modelId: id,
      availability: ModelAvailability.ready,
      diskUsageBytes: importedSize,
    );
    await _persistState();
    _emitState();
    return model;
  }

  Future<bool> _isGguf(File file) async {
    if (!await file.exists() || await file.length() < 24) return false;
    final input = await file.open();
    try {
      final bytes = await input.read(4);
      return bytes.length == 4 &&
          bytes[0] == 0x47 &&
          bytes[1] == 0x47 &&
          bytes[2] == 0x55 &&
          bytes[3] == 0x46;
    } finally {
      await input.close();
    }
  }

  Future<void> _copyStreamWithProgress(
    Stream<List<int>> stream,
    File target,
    int size,
  ) async {
    final expectedSize = size > 0 ? size : null;
    var copied = 0;
    _importProgress = 0;
    _emitState();
    RandomAccessFile? output;
    try {
      output = await target.open(mode: FileMode.write);
      await for (final chunk in stream) {
        await output.writeFrom(chunk);
        copied += chunk.length;
        _importProgress = expectedSize == null ? 0 : copied / expectedSize;
        _emitState();
      }
      await output.flush();
    } finally {
      await output?.close();
      _importProgress = null;
      _emitState();
    }
    if (expectedSize != null && copied != expectedSize) {
      throw const FileSystemException('GGUF 文件复制不完整');
    }
  }

  Future<bool> isModelDownloaded(String id) async {
    final model = ModelRegistry.getById(id);
    return model?.filePath != null && await _isGguf(File(model!.filePath!));
  }

  Future<int> getModelDiskUsage(String id) async {
    final model = ModelRegistry.getById(id);
    if (model?.filePath == null) return 0;
    final file = File(model!.filePath!);
    if (!await file.exists()) return 0;
    return await file.length();
  }

  Future<void> loadModel(String id) async {
    final model = ModelRegistry.getById(id);
    if (model == null || !model.isOffline || model.filePath == null) {
      throw ArgumentError('Import a GGUF model before loading it');
    }
    if (!await _isGguf(File(model.filePath!))) {
      throw PlatformException(
          code: 'INVALID_GGUF', message: 'GGUF file is missing or invalid');
    }
    if (_loadedModelId == id && _loadState == ModelLoadState.loaded) return;
    await unloadModel();
    _setLoadState(ModelLoadState.loading);
    try {
      if (_loadModelOverride != null) {
        await _loadModelOverride!(id, model.filePath!, 'auto');
        _activeBackend = 'Test';
      } else {
        final info = await _native.invokeMapMethod<String, dynamic>(
          'loadModel',
          {'modelPath': model.filePath},
        );
        _activeBackend = info?['backend'] as String? ?? 'CPU';
      }
      _loadedModelId = id;
      _backendController.add(_activeBackend);
      _loadError = null;
      _setLoadState(ModelLoadState.loaded);
      _states[id] = _states[id]!.copyWith(
        availability: ModelAvailability.ready,
        diskUsageBytes: await getModelDiskUsage(id),
      );
      _emitState();
    } catch (error) {
      _loadedModelId = null;
      _activeBackend = null;
      _backendController.add(null);
      _loadError = error.toString();
      _setLoadState(ModelLoadState.error);
      rethrow;
    }
  }

  Future<void> unloadModel() async {
    if (_loadedModelId == null && _loadState != ModelLoadState.error) return;
    try {
      if (_unloadModelOverride != null) {
        await _unloadModelOverride!();
      } else {
        await _native.invokeMethod<void>('unloadModel');
      }
    } catch (error) {
      debugPrint('[LocalLLM] Unload warning: $error');
    }
    _loadedModelId = null;
    _activeBackend = null;
    _backendController.add(null);
    _loadError = null;
    _setLoadState(ModelLoadState.unloaded);
  }

  Future<void> deleteModel(String id) async {
    if (_loadedModelId == id) await unloadModel();
    final model = ModelRegistry.getById(id);
    if (model?.filePath != null) {
      final file = File(model!.filePath!);
      if (await file.exists()) await file.delete();
    }
    ModelRegistry.unregisterImported(id);
    _modelIndex.remove(id);
    _states.remove(id);
    await _persistState();
    _emitState();
  }

  Future<int> getGpuMemoryMB() async => -1;

  Future<String> generate(String messagesJson,
      {String? toolsJson, int maxTokens = 2048}) async {
    if (_loadedModelId == null || _loadState != ModelLoadState.loaded) {
      throw StateError('No GGUF model is loaded');
    }
    _setLoadState(ModelLoadState.generating);
    try {
      final response = _generateOverride != null
          ? await _generateOverride!(messagesJson, toolsJson, maxTokens)
          : await _native.invokeMethod<String>('generate', {
              'messagesJson': messagesJson,
              'toolsJson': toolsJson,
              'maxTokens': maxTokens,
            });
      if (response == null) throw StateError('llama.cpp returned no response');
      _setLoadState(ModelLoadState.loaded);
      return response;
    } catch (_) {
      _setLoadState(ModelLoadState.loaded);
      rethrow;
    }
  }

  Future<String?> _getPersistedStates() async =>
      _getPersistedStatesOverride != null
          ? _getPersistedStatesOverride!()
          : StorageService.instance.getOfflineModelStates();

  Future<void> _persistState() async {
    final encoded = jsonEncode(_modelIndex);
    if (_setPersistedStatesOverride != null) {
      await _setPersistedStatesOverride!(encoded);
    } else {
      await StorageService.instance.setOfflineModelStates(encoded);
    }
  }

  ModelInfo? _modelFromJson(String id, Map<String, dynamic> data) {
    final path = data['filePath'] as String?;
    if (path == null) return null;
    return ModelInfo(
      id: id,
      displayName:
          data['displayName'] as String? ?? File(path).uri.pathSegments.last,
      description: data['description'] as String? ?? 'Imported GGUF model',
      provider: ModelProvider.offline,
      filePath: path,
    );
  }

  void _emitState() => _stateController.add(Map.unmodifiable(_states));
  void _setLoadState(ModelLoadState state) {
    _loadState = state;
    _loadStateController.add(state);
  }

  @visibleForTesting
  Future<String?> getPersistedStatesForTesting() => _getPersistedStates();

  void dispose() {
    _stateController.close();
    _loadStateController.close();
    _backendController.close();
  }
}
