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
      type: FileType.custom,
      allowedExtensions: const ['gguf'],
      allowMultiple: false,
      withData: false,
    );
    final path = picked?.files.single.path;
    return path == null ? null : importGgufFile(File(path));
  }

  @visibleForTesting
  Future<ModelInfo> importGgufFile(File source) async {
    if (!await _isGguf(source)) {
      throw const FormatException(
          'Selected file does not have a valid GGUF header');
    }
    final directory = await getModelsDirectory();
    await directory.create(recursive: true);
    final fileName = source.uri.pathSegments.last;
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final id = 'gguf-${DateTime.now().microsecondsSinceEpoch}';
    final destination = File('${directory.path}/$id-$safeName');
    final temporary = File('${destination.path}.partial');
    try {
      await _copyFileWithProgress(source, temporary);
      if (!await _isGguf(temporary)) {
        throw const FormatException(
            'Copied model failed GGUF header validation');
      }
      await temporary.rename(destination.path);
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
    final size = await destination.length();
    final model = ModelInfo(
      id: id,
      displayName: fileName,
      description:
          'GGUF · ${(size / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB',
      provider: ModelProvider.offline,
      filePath: destination.path,
      estimatedSizeBytes: size,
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
      diskUsageBytes: size,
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

  Future<void> _copyFileWithProgress(File source, File target) async {
    var copied = 0;
    final size = await source.length();
    _importProgress = 0;
    _emitState();
    RandomAccessFile? input;
    RandomAccessFile? output;
    try {
      input = await source.open();
      output = await target.open(mode: FileMode.write);
      while (true) {
        final chunk = await input.read(1024 * 1024);
        if (chunk.isEmpty) break;
        await output.writeFrom(chunk);
        copied += chunk.length;
        _importProgress = size == 0 ? 0 : copied / size;
        _emitState();
      }
      await output.flush();
    } finally {
      await input?.close();
      await output?.close();
      _importProgress = null;
      _emitState();
    }
    if (copied != size) throw const FileSystemException('Incomplete GGUF copy');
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
