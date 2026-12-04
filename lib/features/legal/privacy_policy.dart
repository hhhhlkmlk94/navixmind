import 'package:flutter/material.dart';

import 'package:navixmind/app/theme.dart';

/// Privacy Policy screen for NavixMind.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const String privacyText = '''隐私政策
更新日期：2025 年 2 月

NavixMind（“本应用”）是一款开源 Android 应用。本政策说明本应用如何处理数据。

1. 数据收集
开发者无法访问你的对话、文件或个人数据。本应用通过 Firebase 收集匿名使用统计和崩溃报告，以改进应用。我们不会收集个人信息、对话内容或 API Key。

2. 你的数据
API Key、对话记录、设置和处理后的文件均存储在你的设备上。你可以通过设备设置删除本应用数据。

3. 设备端 AI 模型
本应用提供可选的本地 AI 模型，完全在设备上运行。使用本地模型时，提示词、对话和生成内容不会发送到外部服务器。模型文件保存在设备上；下载模型需要联网，会从 Hugging Face 等第三方仓库获取模型权重，不会上传个人数据。本地模型由包括阿里云（通义千问）在内的第三方提供，不会学习或保留你的数据。

4. 第三方服务
- OpenAI 兼容云端 API：对话会发送到你配置的服务端点，并使用你提供的 API Key。该服务的隐私政策适用。本地 GGUF 推理不会将提示词发送到云端。
- Google 服务（可选）：登录 Google 后，本应用会使用你的账号访问 Google API（日历、Gmail）。Google 的隐私政策适用。
- Hugging Face：下载本地模型时会获取模型权重，不会发送个人数据。该下载行为受其隐私政策约束。
- Firebase Analytics 和 Crashlytics：收集匿名使用统计和崩溃报告，不包含个人数据或对话内容。

5. 无需注册账号
本应用不要求创建账号。Google 登录为可选功能，仅用于访问 Google 服务。

6. 数据控制
你可以随时删除 API Key、清除对话记录、在设置中删除已下载模型、断开 Google 账号，或卸载应用以删除所有本地数据。

7. 儿童
本应用不面向未满 16 周岁的儿童。

8. 政策变更
本政策可能随时更新。继续使用本应用即表示接受更新后的政策。

联系邮箱：support@navixmind.ai''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NavixTheme.background,
      appBar: AppBar(
        backgroundColor: NavixTheme.background,
        title: const Text('隐私政策'),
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Text(
          privacyText,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: NavixTheme.textPrimary,
                height: 1.6,
              ),
        ),
      ),
    );
  }
}
