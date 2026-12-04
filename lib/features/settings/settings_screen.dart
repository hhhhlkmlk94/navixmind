import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/theme.dart';
import '../../core/bridge/bridge.dart';
import '../../core/constants/defaults.dart';
import '../../core/models/model_registry.dart';
import '../../core/services/analytics_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/local_llm_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/database/database.dart';
import '../../core/database/collections/api_usage.dart';
import '../legal/terms_of_service.dart';
import '../legal/privacy_policy.dart';

bool _extraLicensesRegistered = false;

void _registerExtraLicenses() {
  if (_extraLicensesRegistered) return;
  _extraLicensesRegistered = true;

  LicenseRegistry.addLicense(() async* {
    const entries = <(String package, String license, String text)>[
      // Python packages (runtime, via Chaquopy)
      (
        'requests',
        'Apache-2.0',
        'Copyright 2019 Kenneth Reitz\n\n'
            'Licensed under the Apache License, Version 2.0 (the "License"); '
            'you may not use this file except in compliance with the License. '
            'You may obtain a copy of the License at\n\n'
            '    http://www.apache.org/licenses/LICENSE-2.0\n\n'
            'Unless required by applicable law or agreed to in writing, software '
            'distributed under the License is distributed on an "AS IS" BASIS, '
            'WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.'
      ),
      (
        'beautifulsoup4',
        'MIT',
        'Copyright (c) Leonard Richardson\n\n'
            'Permission is hereby granted, free of charge, to any person obtaining a copy '
            'of this software and associated documentation files (the "Software"), to deal '
            'in the Software without restriction, including without limitation the rights '
            'to use, copy, modify, merge, publish, distribute, sublicense, and/or sell '
            'copies of the Software, and to permit persons to whom the Software is '
            'furnished to do so, subject to the following conditions:\n\n'
            'The above copyright notice and this permission notice shall be included in all '
            'copies or substantial portions of the Software.\n\n'
            'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.'
      ),
      (
        'lxml',
        'BSD-3-Clause',
        'Copyright (c) lxml project\n\n'
            'Redistribution and use in source and binary forms, with or without '
            'modification, are permitted provided that the following conditions are met:\n\n'
            '1. Redistributions of source code must retain the above copyright notice.\n'
            '2. Redistributions in binary form must reproduce the above copyright notice.\n'
            '3. Neither the name of the project nor the names of its contributors may be '
            'used to endorse or promote products derived from this software without '
            'specific prior written permission.\n\n'
            'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS".'
      ),
      (
        'pypdf',
        'BSD-3-Clause',
        'Copyright (c) pypdf contributors\n\n'
            'Redistribution and use in source and binary forms, with or without '
            'modification, are permitted provided that the following conditions are met:\n\n'
            '1. Redistributions of source code must retain the above copyright notice.\n'
            '2. Redistributions in binary form must reproduce the above copyright notice.\n'
            '3. Neither the name of the project nor the names of its contributors may be '
            'used to endorse or promote products derived from this software without '
            'specific prior written permission.\n\n'
            'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS".'
      ),
      (
        'reportlab',
        'BSD-3-Clause',
        'Copyright (c) ReportLab Europe Ltd. 2000-2024\n\n'
            'Redistribution and use in source and binary forms, with or without '
            'modification, are permitted provided that the following conditions are met:\n\n'
            '1. Redistributions of source code must retain the above copyright notice.\n'
            '2. Redistributions in binary form must reproduce the above copyright notice.\n'
            '3. Neither the name of the project nor the names of its contributors may be '
            'used to endorse or promote products derived from this software without '
            'specific prior written permission.\n\n'
            'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS".'
      ),
      (
        'python-docx',
        'MIT',
        'Copyright (c) Steve Canny\n\n'
            'Permission is hereby granted, free of charge, to any person obtaining a copy '
            'of this software and associated documentation files (the "Software"), to deal '
            'in the Software without restriction, including without limitation the rights '
            'to use, copy, modify, merge, publish, distribute, sublicense, and/or sell '
            'copies of the Software, and to permit persons to whom the Software is '
            'furnished to do so, subject to the following conditions:\n\n'
            'The above copyright notice and this permission notice shall be included in all '
            'copies or substantial portions of the Software.\n\n'
            'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.'
      ),
      (
        'Pillow',
        'HPND',
        'The Python Imaging Library (PIL) is\n\n'
            '    Copyright (c) 1997-2011 by Secret Labs AB\n'
            '    Copyright (c) 1995-2011 by Fredrik Lundh and contributors\n\n'
            'Pillow is the friendly PIL fork. It is\n\n'
            '    Copyright (c) 2010-2024 by Jeffrey A. Clark and contributors\n\n'
            'Like PIL, Pillow is licensed under the open source HPND License.'
      ),
      (
        'yt-dlp',
        'Unlicense',
        'This is free and unencumbered software released into the public domain.\n\n'
            'Anyone is free to copy, modify, publish, use, compile, sell, or distribute '
            'this software, either in source code form or as a compiled binary, for any '
            'purpose, commercial or non-commercial, and by any means.'
      ),
      (
        'numpy',
        'BSD-3-Clause',
        'Copyright (c) 2005-2024 NumPy Developers\n\n'
            'Redistribution and use in source and binary forms, with or without '
            'modification, are permitted provided that the following conditions are met:\n\n'
            '1. Redistributions of source code must retain the above copyright notice.\n'
            '2. Redistributions in binary form must reproduce the above copyright notice.\n'
            '3. Neither the name of the project nor the names of its contributors may be '
            'used to endorse or promote products derived from this software without '
            'specific prior written permission.\n\n'
            'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS".'
      ),
      (
        'pandas',
        'BSD-3-Clause',
        'Copyright (c) 2008-2024 AQR Capital Management, LLC, Lambda Foundry, Inc. '
            'and PyData Development Team\n\n'
            'Redistribution and use in source and binary forms, with or without '
            'modification, are permitted provided that the following conditions are met:\n\n'
            '1. Redistributions of source code must retain the above copyright notice.\n'
            '2. Redistributions in binary form must reproduce the above copyright notice.\n'
            '3. Neither the name of the project nor the names of its contributors may be '
            'used to endorse or promote products derived from this software without '
            'specific prior written permission.\n\n'
            'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS".'
      ),
      (
        'matplotlib',
        'PSF-based',
        'Copyright (c) 2012-2024 Matplotlib Development Team\n\n'
            'Matplotlib is licensed under the terms of a license based on the '
            'Python Software Foundation (PSF) license.\n\n'
            '1. This LICENSE AGREEMENT is between the Matplotlib Development Team '
            'and the Individual or Organization ("Licensee") accessing and otherwise '
            'using matplotlib software in source or binary form and its associated '
            'documentation.\n\n'
            '2. Subject to the terms and conditions of this License Agreement, the '
            'Matplotlib Development Team hereby grants Licensee a nonexclusive, '
            'royalty-free, world-wide license to reproduce, analyze, test, perform '
            'and/or display publicly, prepare derivative works, distribute, and '
            'otherwise use matplotlib alone or in any derivative version.\n\n'
            'https://matplotlib.org/stable/users/project/license.html'
      ),
      (
        'python-dateutil',
        'Apache-2.0 / BSD',
        'Copyright (c) Gustavo Niemeyer, Paul Ganssle\n\n'
            'Licensed under the Apache License, Version 2.0, or the BSD 3-Clause License, '
            'at your option.'
      ),
      (
        'urllib3',
        'MIT',
        'Copyright (c) Andrey Petrov and contributors\n\n'
            'Permission is hereby granted, free of charge, to any person obtaining a copy '
            'of this software and associated documentation files (the "Software"), to deal '
            'in the Software without restriction, including without limitation the rights '
            'to use, copy, modify, merge, publish, distribute, sublicense, and/or sell '
            'copies of the Software, and to permit persons to whom the Software is '
            'furnished to do so, subject to the following conditions:\n\n'
            'The above copyright notice and this permission notice shall be included in all '
            'copies or substantial portions of the Software.\n\n'
            'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.'
      ),
      // Native / Android libraries
      (
        'FFmpeg (via ffmpeg_kit)',
        'LGPL-3.0',
        'Copyright (c) FFmpeg contributors\n\n'
            'FFmpeg is free software; you can redistribute it and/or modify it under the '
            'terms of the GNU Lesser General Public License as published by the Free '
            'Software Foundation; either version 3 of the License, or (at your option) '
            'any later version.\n\n'
            'FFmpeg is distributed in the hope that it will be useful, but WITHOUT ANY '
            'WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR '
            'A PARTICULAR PURPOSE. See the GNU Lesser General Public License for more details.'
      ),
      (
        'Chaquopy',
        'MIT',
        'Copyright (c) Chaquo Ltd\n\n'
            'Permission is hereby granted, free of charge, to any person obtaining a copy '
            'of this software and associated documentation files (the "Software"), to deal '
            'in the Software without restriction, including without limitation the rights '
            'to use, copy, modify, merge, publish, distribute, sublicense, and/or sell '
            'copies of the Software, and to permit persons to whom the Software is '
            'furnished to do so, subject to the following conditions:\n\n'
            'The above copyright notice and this permission notice shall be included in all '
            'copies or substantial portions of the Software.\n\n'
            'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.'
      ),
      (
        'ML Kit Text Recognition',
        'Google APIs Terms of Service',
        'Copyright (c) Google LLC\n\n'
            'Use of ML Kit is subject to the Google APIs Terms of Service and the '
            'Google ML Kit Terms of Service.\n\n'
            'https://developers.google.com/ml-kit/terms'
      ),
      (
        'ML Kit Face Detection',
        'Google APIs Terms of Service',
        'Copyright (c) Google LLC\n\n'
            'Use of ML Kit is subject to the Google APIs Terms of Service and the '
            'Google ML Kit Terms of Service.\n\n'
            'https://developers.google.com/ml-kit/terms'
      ),
      (
        'Firebase',
        'Apache-2.0',
        'Copyright (c) Google LLC\n\n'
            'Licensed under the Apache License, Version 2.0 (the "License"); '
            'you may not use this file except in compliance with the License. '
            'You may obtain a copy of the License at\n\n'
            '    http://www.apache.org/licenses/LICENSE-2.0\n\n'
            'Unless required by applicable law or agreed to in writing, software '
            'distributed under the License is distributed on an "AS IS" BASIS, '
            'WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.'
      ),
      (
        'Kotlin Coroutines',
        'Apache-2.0',
        'Copyright (c) JetBrains s.r.o. and Kotlin Programming Language contributors\n\n'
            'Licensed under the Apache License, Version 2.0 (the "License"); '
            'you may not use this file except in compliance with the License. '
            'You may obtain a copy of the License at\n\n'
            '    http://www.apache.org/licenses/LICENSE-2.0\n\n'
            'Unless required by applicable law or agreed to in writing, software '
            'distributed under the License is distributed on an "AS IS" BASIS, '
            'WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.'
      ),
    ];

    for (final (package, license, text) in entries) {
      yield LicenseEntryWithLineBreaks(
        [package],
        '$license\n\n$text',
      );
    }
  });
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isLoading = true;
  bool _hasApiKey = false;
  String _apiBaseUrl = 'https://api.openai.com/v1';
  String _apiModel = '';
  bool _isGoogleConnected = false;
  int _todayTokens = 0;
  int _monthTokens = 0;
  int _dailyTokenLimit = 100000;
  int _monthlyTokenLimit = 1000000;
  bool _limitEnabled = true;
  String _preferredModel = '';
  int _toolTimeout = 30;
  int _maxIterations = 50;
  int _maxToolCalls = 50;
  int _maxTokens = 16384;
  bool _hasCustomPrompt = false;
  bool _selfImproveEnabled = false;
  bool _hasMentioraKey = false;
  Map<String, OfflineModelState> _offlineModelStates = {};
  StreamSubscription<Map<String, OfflineModelState>>? _offlineStateSubscription;
  ModelLoadState _modelLoadState = ModelLoadState.unloaded;
  StreamSubscription<ModelLoadState>? _loadStateSubscription;
  StreamSubscription<String?>? _backendSubscription;
  String? _activeBackend;
  double? _importProgress;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _initOfflineModelListener();
    AnalyticsService.instance.settingsOpened();
  }

  void _initOfflineModelListener() {
    _offlineModelStates = LocalLLMService.instance.modelStates;
    _modelLoadState = LocalLLMService.instance.loadState;
    _importProgress = LocalLLMService.instance.importProgress;
    _offlineStateSubscription =
        LocalLLMService.instance.stateStream.listen((states) {
      if (mounted) {
        setState(() {
          _offlineModelStates = states;
          _importProgress = LocalLLMService.instance.importProgress;
        });
      }
    });
    _loadStateSubscription =
        LocalLLMService.instance.loadStateStream.listen((state) {
      if (mounted) {
        setState(() => _modelLoadState = state);
      }
    });
    _activeBackend = LocalLLMService.instance.activeBackend;
    _backendSubscription =
        LocalLLMService.instance.backendStream.listen((backend) {
      if (mounted) setState(() => _activeBackend = backend);
    });
  }

  @override
  void dispose() {
    _offlineStateSubscription?.cancel();
    _loadStateSubscription?.cancel();
    _backendSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final hasKey = await StorageService.instance.hasApiKey();
    final apiConfig = await StorageService.instance.getCloudApiConfig();
    final isConnected = AuthService.instance.isSignedIn;
    final usageRepo = ApiUsageRepository(NavixDatabase.instance);
    final dailyTokens = await usageRepo.getTodayTokens();
    final monthlyTokens = await usageRepo.getMonthTokens();
    final dailyLimit = await StorageService.instance.getDailyTokenLimit();
    final monthlyLimit = await StorageService.instance.getMonthlyTokenLimit();
    final limitEnabled = await StorageService.instance.isCostLimitEnabled();
    final preferredModel = await StorageService.instance.getPreferredModel();
    final toolTimeout = await StorageService.instance.getToolTimeout();
    final maxIterations = await StorageService.instance.getMaxIterations();
    final maxToolCalls = await StorageService.instance.getMaxToolCalls();
    final maxTokens = await StorageService.instance.getMaxTokens();
    final customPrompt = await StorageService.instance.getSystemPrompt();
    final selfImproveEnabled =
        await StorageService.instance.isSelfImproveEnabled();
    final hasMentioraKey = await StorageService.instance.hasMentioraApiKey();

    setState(() {
      _isLoading = false;
      _hasApiKey = hasKey;
      _apiBaseUrl = apiConfig['baseUrl']!;
      _apiModel = apiConfig['model']!;
      _isGoogleConnected = isConnected;
      _todayTokens = dailyTokens['total'] ?? 0;
      _monthTokens = monthlyTokens['total'] ?? 0;
      _dailyTokenLimit = dailyLimit;
      _monthlyTokenLimit = monthlyLimit;
      _limitEnabled = limitEnabled;
      _preferredModel = preferredModel;
      _toolTimeout = toolTimeout;
      _maxIterations = maxIterations;
      _maxToolCalls = maxToolCalls;
      _maxTokens = maxTokens;
      _hasCustomPrompt = customPrompt != null;
      _selfImproveEnabled = selfImproveEnabled;
      _hasMentioraKey = hasMentioraKey;
    });
  }

  Future<void> _setApiKey() async {
    final controller = TextEditingController();
    final result = await showDialog<String?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('云端 API Key'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'API Key（可选；留空则移除）',
          ),
          obscureText: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );

    if (result != null) {
      if (result.isEmpty) {
        await StorageService.instance.deleteApiKey();
        await PythonBridge.instance.setApiKey('');
        setState(() {
          _hasApiKey = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('已移除 API Key')),
          );
        }
      } else {
        await StorageService.instance.setApiKey(result);
        await PythonBridge.instance.setApiKey(result);
        setState(() {
          _hasApiKey = true;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('API Key 已保存')),
          );
        }
      }
    }
  }

  Future<void> _configureCloudApi() async {
    final baseController = TextEditingController(text: _apiBaseUrl);
    final modelController = TextEditingController(text: _apiModel);
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
          title: const Text('OpenAI 兼容 API'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('openai-base-url'),
                  controller: baseController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'API 地址',
                    hintText: 'https://api.openai.com/v1',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('openai-model-id'),
                  controller: modelController,
                  decoration: const InputDecoration(
                    labelText: '模型 ID',
                    hintText: '使用“拉取模型”选择或输入 ID',
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      final models = await _fetchOpenAiModels(
                        baseController.text.trim(),
                      );
                      if (!context.mounted) return;
                      if (models.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('未获取到模型，请检查 API 地址和 Key（部分服务无需 Key）'),
                          ),
                        );
                        return;
                      }
                      final selected = await showModalBottomSheet<String>(
                        context: context,
                        builder: (sheetContext) => SafeArea(
                          child: ListView(
                            shrinkWrap: true,
                            children: models
                                .map((id) => ListTile(
                                      title: Text(id),
                                      onTap: () => Navigator.pop(sheetContext, id),
                                    ))
                                .toList(),
                          ),
                        ),
                      );
                      if (selected != null) modelController.text = selected;
                    },
                    icon: const Icon(Icons.cloud_download_outlined),
                    label: const Text('拉取模型列表'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消')),
            ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('保存')),
          ],
        ),
    );
    if (save != true) return;
    final baseUrl = baseController.text.trim();
    final model = modelController.text.trim();
    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        !uri.hasScheme ||
        !{'http', 'https'}.contains(uri.scheme) ||
        model.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请输入有效的 API 地址和模型 ID')),
        );
      }
      return;
    }
    await StorageService.instance.setCloudApiConfig(
      baseUrl: baseUrl,
      model: model,
    );
    await PythonBridge.instance.setCloudApiConfig({
      'baseUrl': baseUrl,
      'model': model,
    });
    if (mounted) {
      setState(() {
        _apiBaseUrl = baseUrl;
        _apiModel = model;
      });
    }
  }

  Future<List<String>> _fetchOpenAiModels(String baseUrl) async {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) return [];
    final basePath = uri.path
        .replaceFirst(RegExp(r'/+$'), '')
        .replaceFirst(RegExp(r'/chat/completions$'), '');
    final modelsUri = uri.replace(
      path: '${basePath.isEmpty ? '' : basePath}/models',
      query: null,
      fragment: null,
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final apiKey = await StorageService.instance.getApiKey();
      final request = await client.getUrl(modelsUri).timeout(
            const Duration(seconds: 20),
          );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (apiKey != null && apiKey.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
      }
      final response = await request.close().timeout(
            const Duration(seconds: 20),
          );
      if (response.statusCode != HttpStatus.ok) return [];
      final body = jsonDecode(await utf8.decodeStream(response));
      if (body is! Map<String, dynamic> || body['data'] is! List) return [];
      final ids = (body['data'] as List)
          .whereType<Map>()
          .map((item) => item['id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
      return ids;
    } catch (error) {
      debugPrint('[Settings] Model list fetch failed: $error');
      return [];
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _setMentioraKey() async {
    final controller = TextEditingController();
    final result = await showDialog<String?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mentiora 追踪 Key'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: '输入密钥（留空则移除）',
          ),
          obscureText: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );

    if (result != null) {
      if (result.isEmpty) {
        await StorageService.instance.deleteMentioraApiKey();
        setState(() {
          _hasMentioraKey = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('已移除 Mentiora 密钥')),
          );
        }
      } else {
        await StorageService.instance.setMentioraApiKey(result);
        // Send to Python immediately so tracing activates without restart
        try {
          await PythonBridge.instance.setMentioraApiKey(result);
        } catch (e) {
          debugPrint('Failed to send Mentiora key to Python: $e');
        }
        setState(() {
          _hasMentioraKey = true;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Mentiora 密钥已保存')),
          );
        }
      }
    }
  }

  Future<void> _connectGoogle() async {
    try {
      final account = await AuthService.instance.signIn();
      setState(() {
        _isGoogleConnected = AuthService.instance.isSignedIn;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(account != null
                ? 'Google account connected!'
                : 'Sign-in cancelled'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('登录失败：$e')),
        );
      }
    }
  }

  Future<void> _disconnectGoogle() async {
    await AuthService.instance.disconnect();
    setState(() {
      _isGoogleConnected = false;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已断开 Google 账号')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NavixTheme.background,
      appBar: AppBar(
        backgroundColor: NavixTheme.background,
        title: const Text('设置'),
        leading: IconButton(
          icon: Text(
            NavixTheme.iconClose,
            style: TextStyle(
              fontSize: 24,
              color: NavixTheme.textPrimary,
            ),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // API Key Section
          _SectionHeader(title: 'API 配置'),
          _SettingsTile(
            title: '云端 API Key',
            subtitle: _isLoading ? '加载中…' : (_hasApiKey ? '已配置' : '未配置'),
            trailing: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : (_hasApiKey
                    ? Text(
                        NavixTheme.iconCheck,
                        style: TextStyle(
                          fontSize: 20,
                          color: NavixTheme.success,
                        ),
                      )
                    : null),
            onTap: _isLoading ? null : _setApiKey,
          ),
          _SettingsTile(
            title: 'OpenAI 兼容云端 API',
            subtitle: _apiModel.isEmpty
                ? '尚未选择模型'
                : '$_apiModel · $_apiBaseUrl',
            onTap: _isLoading ? null : _configureCloudApi,
          ),
          _SettingsTile(
            title: 'Mentiora 追踪 Key',
            subtitle: _isLoading ? '加载中…' : (_hasMentioraKey ? '已配置' : '可选'),
            trailing: _isLoading
                ? null
                : (_hasMentioraKey
                    ? Text(
                        NavixTheme.iconCheck,
                        style: TextStyle(
                          fontSize: 20,
                          color: NavixTheme.success,
                        ),
                      )
                    : null),
            onTap: _isLoading ? null : _setMentioraKey,
          ),

          // Model Selection
          _ModelSelector(
            selectedModel: _isLoading ? '' : _preferredModel,
            cloudModelLabel: _apiModel.isEmpty
                ? '使用设置中的 OpenAI 兼容 API'
                : '$_apiModel · $_apiBaseUrl',
            offlineModelStates: _offlineModelStates,
            loadedModelId: LocalLLMService.instance.loadedModelId,
            activeBackend: _activeBackend,
            importProgress: _importProgress,
            modelLoadState: _modelLoadState,
            onChanged: (model) async {
              if (model.isEmpty &&
                  LocalLLMService.instance.loadedModelId != null) {
                await LocalLLMService.instance.unloadModel();
              }
              await StorageService.instance.setPreferredModel(model);
              if (!mounted) return;
              setState(() => _preferredModel = model);
            },
            onUnloadModel: () async {
              await LocalLLMService.instance.unloadModel();
            },
            onDeleteModel: (modelId) async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('删除模型'),
                  content: Text(
                    '确定删除 ${ModelRegistry.getById(modelId)?.displayName ?? modelId}？删除后可重新导入。',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(
                        '删除',
                        style: TextStyle(color: NavixTheme.error),
                      ),
                    ),
                  ],
                ),
              );
              if (confirm == true) {
                await LocalLLMService.instance.deleteModel(modelId);
                // If the selected local model is deleted, return to cloud mode.
                if (_preferredModel == modelId) {
                  await StorageService.instance.setPreferredModel('');
                  setState(() => _preferredModel = '');
                }
              }
            },
            onImportModel: _importGguf,
          ),

          // System Prompt
          _SettingsTile(
            title: '系统提示词',
            subtitle: _hasCustomPrompt ? '自定义' : '默认',
            onTap: () async {
              await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => const _SystemPromptEditor(),
                ),
              );
              // Refresh state after returning
              final prompt = await StorageService.instance.getSystemPrompt();
              setState(() => _hasCustomPrompt = prompt != null);
            },
          ),

          // 自我改进
          _SettingsTile(
            title: '自动优化提示词',
            subtitle:
                '在对话中显示自动优化系统提示词按钮',
            trailing: Switch(
              value: _selfImproveEnabled,
              onChanged: (value) async {
                await StorageService.instance.setSelfImproveEnabled(value);
                setState(() => _selfImproveEnabled = value);
              },
              activeColor: NavixTheme.primary,
            ),
          ),

          // 工具超时
          _SettingsTile(
            title: '工具超时',
            subtitle: '${_toolTimeout} 秒 — OCR 等原生工具的最长等待时间',
            trailing: DropdownButton<int>(
              value: _toolTimeout,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: 15, child: Text('15s')),
                DropdownMenuItem(value: 30, child: Text('30s')),
                DropdownMenuItem(value: 60, child: Text('60s')),
                DropdownMenuItem(value: 120, child: Text('120s')),
              ],
              onChanged: (value) async {
                if (value != null) {
                  await StorageService.instance.setToolTimeout(value);
                  setState(() => _toolTimeout = value);
                }
              },
            ),
          ),

          // 智能体限制
          _SettingsTile(
            title: '单次查询最大步骤数',
            subtitle: '$_maxIterations — 达到后停止处理',
            trailing: DropdownButton<int>(
              value: _maxIterations,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: 10, child: Text('10')),
                DropdownMenuItem(value: 25, child: Text('25')),
                DropdownMenuItem(value: 50, child: Text('50')),
                DropdownMenuItem(value: 100, child: Text('100')),
              ],
              onChanged: (value) async {
                if (value != null) {
                  await StorageService.instance.setMaxIterations(value);
                  setState(() => _maxIterations = value);
                }
              },
            ),
          ),
          _SettingsTile(
            title: '单次查询最大工具调用次数',
            subtitle: '$_maxToolCalls — 达到后停止处理',
            trailing: DropdownButton<int>(
              value: _maxToolCalls,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: 15, child: Text('15')),
                DropdownMenuItem(value: 25, child: Text('25')),
                DropdownMenuItem(value: 50, child: Text('50')),
                DropdownMenuItem(value: 100, child: Text('100')),
              ],
              onChanged: (value) async {
                if (value != null) {
                  await StorageService.instance.setMaxToolCalls(value);
                  setState(() => _maxToolCalls = value);
                }
              },
            ),
          ),
          _SettingsTile(
            title: '单次响应最大 Token 数',
            subtitle: '$_maxTokens — 每次 API 请求的上限（数值越大，回复可能越长）',
            trailing: DropdownButton<int>(
              value: _maxTokens,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: 4096, child: Text('4K')),
                DropdownMenuItem(value: 8192, child: Text('8K')),
                DropdownMenuItem(value: 16384, child: Text('16K')),
                DropdownMenuItem(value: 32768, child: Text('32K')),
              ],
              onChanged: (value) async {
                if (value != null) {
                  await StorageService.instance.setMaxTokens(value);
                  setState(() => _maxTokens = value);
                }
              },
            ),
          ),

          const SizedBox(height: 24),

          // Google Account Section
          _SectionHeader(title: '已连接账号'),
          _SettingsTile(
            title: 'Google 账号',
            subtitle: _isGoogleConnected
                ? AuthService.instance.currentUser?.email ?? '已连接'
                : '未连接',
            trailing: _isGoogleConnected
                ? TextButton(
                    onPressed: _disconnectGoogle,
                    child: const Text('断开连接'),
                  )
                : ElevatedButton(
                    onPressed: _connectGoogle,
                    child: const Text('连接'),
                  ),
          ),

          const SizedBox(height: 24),

          // Usage Section
          _SectionHeader(title: '用量与限额'),

          // Token limits toggle
          _SettingsTile(
            title: '启用 Token 限额',
            subtitle: '达到限额时暂停智能体',
            trailing: Switch(
              value: _limitEnabled,
              onChanged: (value) async {
                await StorageService.instance.setCostLimitEnabled(value);
                setState(() => _limitEnabled = value);
              },
              activeColor: NavixTheme.primary,
            ),
          ),

          // Today's usage with progress bar
          _TokenUsageCard(
            title: '今日',
            usedTokens: _todayTokens,
            tokenLimit: _dailyTokenLimit,
            enabled: _limitEnabled,
            onEditLimit: _setDailyTokenLimit,
          ),

          // Month's usage with progress bar
          _TokenUsageCard(
            title: '本月',
            usedTokens: _monthTokens,
            tokenLimit: _monthlyTokenLimit,
            enabled: _limitEnabled,
            onEditLimit: _setMonthlyTokenLimit,
          ),

          const SizedBox(height: 8),

          // Export usage button
          _SettingsTile(
            title: '导出用量数据',
            subtitle: '导出用量历史为 CSV',
            trailing: const Icon(Icons.download, size: 20),
            onTap: _exportUsageData,
          ),

          const SizedBox(height: 24),

          // Legal Section
          _SectionHeader(title: '法律信息'),
          _SettingsTile(
            title: '服务条款',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const TermsOfServiceScreen(),
                ),
              );
            },
          ),
          _SettingsTile(
            title: '隐私政策',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PrivacyPolicyScreen(),
                ),
              );
            },
          ),

          const SizedBox(height: 24),

          // About Section
          _SectionHeader(title: '关于'),
          _SettingsTile(
            title: '版本',
            subtitle: '1.0.0',
          ),
          _SettingsTile(
            title: '开源许可',
            onTap: () {
              _registerExtraLicenses();
              showLicensePage(
                context: context,
                applicationName: 'NavixMind',
                applicationVersion: '1.0.0',
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _importGguf() async {
    try {
      final model = await LocalLLMService.instance.importGguf();
      if (model == null) return;
      setState(
          () => _offlineModelStates = LocalLLMService.instance.modelStates);
      await StorageService.instance.setPreferredModel(model.id);
      if (mounted) setState(() => _preferredModel = model.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已导入 ${model.displayName}')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'GGUF 导入失败：${LocalLLMService.describeGgufImportError(error)}',
            ),
          ),
        );
      }
    }
  }

  Future<void> _setDailyTokenLimit() async {
    final result = await _showTokenLimitDialog('每日 Token 限额', _dailyTokenLimit);
    if (result != null) {
      await StorageService.instance.setDailyTokenLimit(result);
      setState(() => _dailyTokenLimit = result);
    }
  }

  Future<void> _setMonthlyTokenLimit() async {
    final result = await _showTokenLimitDialog('每月 Token 限额', _monthlyTokenLimit);
    if (result != null) {
      await StorageService.instance.setMonthlyTokenLimit(result);
      setState(() => _monthlyTokenLimit = result);
    }
  }

  Future<int?> _showTokenLimitDialog(String title, int currentValue) async {
    final controller = TextEditingController(text: currentValue.toString());
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );

    return showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Token 限额',
                hintText: '例如：100000',
                suffixText: 'tokens',
                helperText: '当前：${_formatTokens(currentValue)}',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [50000, 100000, 500000, 1000000, 5000000].map((preset) {
                return ActionChip(
                  label: Text(_formatTokens(preset)),
                  onPressed: () {
                    controller.text = preset.toString();
                    controller.selection = TextSelection(
                      baseOffset: 0,
                      extentOffset: controller.text.length,
                    );
                  },
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              final value = int.tryParse(
                  controller.text.replaceAll(RegExp(r'[^0-9]'), ''));
              if (value != null && value > 0) {
                Navigator.pop(context, value);
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  String _formatTokens(int tokens) {
    if (tokens >= 1000000) {
      return '${(tokens / 1000000).toStringAsFixed(1)}M tokens';
    } else if (tokens >= 1000) {
      return '${(tokens / 1000).toStringAsFixed(0)}K tokens';
    }
    return '$tokens tokens';
  }

  Future<void> _exportUsageData() async {
    try {
      final usageRepo = ApiUsageRepository(NavixDatabase.instance);
      final csvData = await usageRepo.exportToCsv();

      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final filePath = '${directory.path}/navixmind_usage_$timestamp.csv';

      final file = File(filePath);
      await file.writeAsString(csvData);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已导出至：$filePath'),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: '好的',
              onPressed: () {},
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败：$e')),
        );
      }
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: NavixTheme.textSecondary,
            ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(title),
        subtitle: subtitle != null ? Text(subtitle!) : null,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

class _ModelSelector extends StatelessWidget {
  final String selectedModel;
  final String cloudModelLabel;
  final Map<String, OfflineModelState> offlineModelStates;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onDeleteModel;
  final String? loadedModelId;
  final ModelLoadState modelLoadState;
  final VoidCallback? onUnloadModel;
  final VoidCallback onImportModel;
  final String? activeBackend;
  final double? importProgress;

  const _ModelSelector({
    required this.selectedModel,
    required this.cloudModelLabel,
    required this.offlineModelStates,
    required this.onChanged,
    required this.onDeleteModel,
    this.loadedModelId,
    this.modelLoadState = ModelLoadState.unloaded,
    this.onUnloadModel,
    required this.onImportModel,
    this.activeBackend,
    this.importProgress,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Radio<String>(
                value: '',
                groupValue: selectedModel,
                onChanged: (_) => onChanged(''),
                activeColor: NavixTheme.primary,
              ),
              title: const Text('云端 API'),
              subtitle: Text(cloudModelLabel),
              onTap: () => onChanged(''),
            ),
            const Divider(height: 16),
            // Offline Models section
            Row(
              children: [
                Expanded(
                  child: Text(
                    '已导入 GGUF 模型（NPU → GPU → CPU）',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: NavixTheme.textSecondary,
                        ),
                  ),
                ),
                if (activeBackend != null)
                  Text(
                    '后端：$activeBackend',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: NavixTheme.textTertiary,
                        ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ...ModelRegistry.offlineModels.map(
              (model) => _buildOfflineModelTile(context, model),
            ),
            const SizedBox(height: 8),
            if (importProgress != null) ...[
              LinearProgressIndicator(value: importProgress),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: importProgress == null ? onImportModel : null,
                icon: const Icon(Icons.file_open),
                label: const Text('从设备导入 GGUF'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineModelTile(BuildContext context, ModelInfo model) {
    final state = offlineModelStates[model.id];
    final availability = state?.availability ?? ModelAvailability.missing;
    final isDownloaded = availability == ModelAvailability.ready;
    final isSelected = selectedModel == model.id;

    return InkWell(
      onTap: isDownloaded ? () => onChanged(model.id) : onImportModel,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Radio<String>(
              value: model.id,
              groupValue: isDownloaded ? selectedModel : null,
              onChanged: isDownloaded
                  ? (value) {
                      if (value != null) onChanged(value);
                    }
                  : null,
              activeColor: NavixTheme.primary,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        model.displayName,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: isSelected && isDownloaded
                                  ? NavixTheme.textPrimary
                                  : NavixTheme.textSecondary,
                              fontWeight: isSelected && isDownloaded
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                      ),
                      const SizedBox(width: 8),
                      if (model.isResearchOnly) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: NavixTheme.warning.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '仅研究',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: NavixTheme.warning,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    model.description,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: NavixTheme.textTertiary,
                        ),
                  ),
                  const SizedBox(height: 4),
                  _buildOfflineModelActions(context, model, state),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineModelActions(
    BuildContext context,
    ModelInfo model,
    OfflineModelState? state,
  ) {
    final availability = state?.availability ?? ModelAvailability.missing;

    switch (availability) {
      case ModelAvailability.missing:
        return SizedBox(
          height: 28,
          child: OutlinedButton.icon(
            onPressed: onImportModel,
            icon: const Icon(Icons.download, size: 16),
            label: const Text('导入 GGUF'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textStyle: const TextStyle(fontSize: 12),
              side: BorderSide(color: NavixTheme.primary),
            ),
          ),
        );

      case ModelAvailability.checking:
        return const Text('正在检查 GGUF…');

      case ModelAvailability.ready:
        final isLoaded = loadedModelId == model.id;
        final isLoading = isLoaded && modelLoadState == ModelLoadState.loading;
        return Row(
          children: [
            if (isLoading) ...[
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: NavixTheme.primary,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '加载中…',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: NavixTheme.primary,
                    ),
              ),
            ] else if (isLoaded && modelLoadState == ModelLoadState.loaded) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: NavixTheme.success.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '已加载',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: NavixTheme.success,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                height: 24,
                child: TextButton(
                  onPressed: onUnloadModel,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(fontSize: 11),
                    foregroundColor: NavixTheme.textTertiary,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('卸载'),
                ),
              ),
            ] else ...[
              Text(
                NavixTheme.iconCheck,
                style: TextStyle(
                  fontSize: 14,
                  color: NavixTheme.success,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                state?.diskUsageFormatted ?? '',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: NavixTheme.success,
                    ),
              ),
            ],
            const SizedBox(width: 8),
            if (!isLoaded)
              SizedBox(
                height: 28,
                child: TextButton(
                  onPressed: () => onDeleteModel(model.id),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(fontSize: 12),
                    foregroundColor: NavixTheme.error,
                  ),
                  child: const Text('删除'),
                ),
              ),
          ],
        );

      case ModelAvailability.error:
        return Row(
          children: [
            Text(
              NavixTheme.iconError,
              style: TextStyle(
                fontSize: 14,
                color: NavixTheme.error,
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                state?.errorMessage ?? 'GGUF 不可用',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: NavixTheme.error,
                    ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 28,
              child: OutlinedButton(
                onPressed: onImportModel,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(fontSize: 12),
                  side: BorderSide(color: NavixTheme.primary),
                ),
                child: const Text('重试'),
              ),
            ),
          ],
        );
    }
  }
}

class _TokenUsageCard extends StatelessWidget {
  final String title;
  final int usedTokens;
  final int tokenLimit;
  final bool enabled;
  final VoidCallback onEditLimit;

  const _TokenUsageCard({
    required this.title,
    required this.usedTokens,
    required this.tokenLimit,
    required this.enabled,
    required this.onEditLimit,
  });

  String _formatTokens(int tokens) {
    if (tokens >= 1000000) {
      return '${(tokens / 1000000).toStringAsFixed(2)}M';
    } else if (tokens >= 1000) {
      return '${(tokens / 1000).toStringAsFixed(1)}K';
    }
    return '$tokens';
  }

  @override
  Widget build(BuildContext context) {
    final progress =
        tokenLimit > 0 ? (usedTokens / tokenLimit).clamp(0.0, 1.0) : 0.0;
    final isWarning = progress > 0.8;
    final isOver = progress >= 1.0;

    final progressColor = isOver
        ? NavixTheme.error
        : isWarning
            ? NavixTheme.warning
            : NavixTheme.primary;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                GestureDetector(
                  onTap: onEditLimit,
                  child: Row(
                    children: [
                      Text(
                        _formatTokens(usedTokens),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: progressColor,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      Text(
                        ' / ${_formatTokens(tokenLimit)} tokens',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: NavixTheme.textTertiary,
                            ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '✎',
                        style: TextStyle(
                          fontSize: 12,
                          color: NavixTheme.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: enabled ? progress : 0,
                backgroundColor: NavixTheme.surfaceVariant,
                valueColor: AlwaysStoppedAnimation<Color>(
                  enabled ? progressColor : NavixTheme.textTertiary,
                ),
                minHeight: 8,
              ),
            ),
            if (isWarning && enabled) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    NavixTheme.iconWarning,
                    style: TextStyle(
                      fontSize: 12,
                      color: progressColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isOver
                        ? 'Limit reached. Agent paused.'
                        : 'Approaching limit (${(progress * 100).toInt()}%)',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: progressColor,
                        ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Full-screen editor for the system prompt.
class _SystemPromptEditor extends StatefulWidget {
  const _SystemPromptEditor();

  @override
  State<_SystemPromptEditor> createState() => _SystemPromptEditorState();
}

class _SystemPromptEditorState extends State<_SystemPromptEditor> {
  late TextEditingController _controller;
  bool _isLoading = true;
  bool _isDirty = false;
  bool _isCustom = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _loadPrompt();
  }

  Future<void> _loadPrompt() async {
    final custom = await StorageService.instance.getSystemPrompt();
    _controller.text = custom ?? defaultSystemPrompt;
    setState(() {
      _isLoading = false;
      _isCustom = custom != null;
      _isDirty = false;
    });
  }

  Future<void> _save() async {
    final text = _controller.text.trim();
    if (text.isEmpty || text == defaultSystemPrompt) {
      await StorageService.instance.resetSystemPrompt();
    } else {
      await StorageService.instance.setSystemPrompt(text);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('系统提示词已保存')),
      );
      Navigator.pop(context, true);
    }
  }

  void _resetToDefault() {
    _controller.text = defaultSystemPrompt;
    setState(() {
      _isDirty = true;
      _isCustom = false;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NavixTheme.background,
      appBar: AppBar(
        backgroundColor: NavixTheme.background,
        title: const Text('系统提示词'),
        actions: [
          TextButton(
            onPressed: _resetToDefault,
            child: const Text('重置'),
          ),
          TextButton(
            onPressed: _isDirty ? _save : null,
            child: const Text('保存'),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isCustom ? '自定义提示词' : '默认提示词',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: NavixTheme.textSecondary,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_controller.text.length} characters',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: NavixTheme.textTertiary,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.all(12),
                      ),
                      onChanged: (_) {
                        if (!_isDirty) {
                          setState(() => _isDirty = true);
                        }
                        // Update char count
                        setState(() {
                          _isCustom =
                              _controller.text.trim() != defaultSystemPrompt;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
