import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/services/storage_service.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  final _apiKeyController = TextEditingController();
  int _currentPage = 0;

  final _pages = [
    const _OnboardingPage(
      icon: '◆',
      title: '欢迎使用 NavixMind',
      description:
          '面向 Android 的 AI 助手。使用自然语言处理文档、管理日历并自动完成任务。',
    ),
    const _OnboardingPage(
      icon: '◰',
      title: '处理各类媒体',
      description:
          '从 PDF 提取文字、裁剪视频并转换文档。所有处理均在设备本地完成。',
    ),
    const _OnboardingPage(
      icon: '◫',
      title: '连接你的服务',
      description:
          '连接 Google 账号，即可通过对话管理日历事件并查看邮件。',
    ),
  ];

  void _nextPage() {
    if (_currentPage < _pages.length) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousPage() {
    _pageController.previousPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _complete() async {
    final apiKey = _apiKeyController.text.trim();
    if (apiKey.isNotEmpty) {
      await StorageService.instance.setApiKey(apiKey);
    }
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NavixTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            // Progress indicator
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: List.generate(
                  _pages.length + 1,
                  (index) => Expanded(
                    child: Container(
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: index <= _currentPage
                            ? NavixTheme.primary
                            : NavixTheme.surfaceVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Pages
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (page) {
                  setState(() {
                    _currentPage = page;
                  });
                },
                children: [
                  ..._pages,
                  _ApiKeyPage(controller: _apiKeyController),
                ],
              ),
            ),

            // Navigation buttons
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  if (_currentPage > 0)
                    TextButton(
                      onPressed: _previousPage,
                      child: const Text('上一步'),
                    )
                  else
                    const SizedBox(width: 80),
                  const Spacer(),
                  if (_currentPage < _pages.length)
                    ElevatedButton(
                      onPressed: _nextPage,
                      child: const Text('下一步'),
                    )
                  else
                    ElevatedButton(
                      onPressed: _complete,
                      child: const Text('开始使用'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }
}

class _OnboardingPage extends StatelessWidget {
  final String icon;
  final String title;
  final String description;

  const _OnboardingPage({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            icon,
            style: TextStyle(
              fontSize: 64,
              color: NavixTheme.primary,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            title,
            style: Theme.of(context).textTheme.displaySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            description,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: NavixTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _ApiKeyPage extends StatelessWidget {
  final TextEditingController controller;

  const _ApiKeyPage({required this.controller});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '⊕',
            style: TextStyle(
              fontSize: 64,
              color: NavixTheme.primary,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            '配置云端 API',
            style: Theme.of(context).textTheme.displaySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            '可在设置中配置 OpenAI 兼容 API 地址、模型 ID 和 API Key；也可以导入本地模型。API Key 可留空（取决于服务要求）。',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: NavixTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'API Key（可选）',
              labelText: '云端 API Key',
            ),
            obscureText: true,
          ),
          const SizedBox(height: 16),
          Text(
            'API Key 会安全地保存在设备上，不会发送到 NavixMind 服务器。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: NavixTheme.textTertiary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
