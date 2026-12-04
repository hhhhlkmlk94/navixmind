import 'package:flutter/material.dart';

import 'package:navixmind/app/theme.dart';

/// Terms of Service screen for NavixMind.
class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  static const String tosText = '''服务条款
更新日期：2025 年 2 月

使用 NavixMind（“本应用”）即表示你同意本条款。如不同意，请勿使用本应用。

1. 按现状提供
本应用按“现状”和“可用状态”提供，不附带任何明示或默示保证，包括适销性、特定用途适用性或不侵权保证。开发者不保证服务持续运行、可靠、准确或始终可用。此条款适用于云端和设备端 AI 功能。

2. API Key 与费用
你可以为 OpenAI 兼容云端端点提供 API Key。你需自行承担服务商收取的 API 使用费用。开发者无法访问你的 API Key，且不对第三方收费负责。

3. 设备端 AI 模型
本应用提供可选的本地 AI 模型，完全在设备上运行。模型由包括阿里云／通义千问在内的第三方开发者提供，并受各自许可协议约束。标记为“仅限研究”的模型仅可用于非商业研究。下载的模型可能占用数 GB 存储空间，你需自行管理设备空间。开发者不保证本地模型生成内容的准确性、质量或安全性。你可以随时在设置中删除已下载模型。

4. 你的内容
无论通过云端端点还是设备端 AI，你都需对使用本应用处理、生成或存储的内容承担全部责任，并遵守服务商的可接受使用政策、适用的模型许可协议及所有适用法律。

5. AI 生成内容
AI 生成内容可能不准确、不完整或不适当。使用前，你需自行审查并核实。开发者不对依赖 AI 生成内容所造成的后果负责。

6. 设备权限
本应用可能请求访问存储、网络等设备资源，仅用于应用功能，包括下载和运行本地 AI 模型。你可以通过设备设置撤销权限。

7. 责任限制
在法律允许的最大范围内，开发者不对任何直接、间接、附带、特殊、后果性或惩罚性损害承担责任，包括数据丢失、API 费用、设备损坏、存储占用、利润损失，或因使用或无法使用本应用而产生的其他损害。

8. 修改与终止
开发者可随时修改、暂停或终止本应用（包括移除或增加 AI 模型），恕不另行通知且不承担责任。本条款可能随时更新；继续使用即表示接受更新后的条款。

9. 第三方许可
本应用包含受各自许可条款约束的第三方软件和 AI 模型。你可在设置的“开源许可”中查看第三方许可摘要，并应遵守所有适用条款。

10. 开源软件
本应用为开源软件。源代码的使用受代码仓库中适用的开源许可约束。

11. 适用法律
本条款受适用法律管辖。任何争议均应由开发者所在地有管辖权的法院解决。

使用 NavixMind 即表示你确认已阅读、理解并同意本条款。''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NavixTheme.background,
      appBar: AppBar(
        backgroundColor: NavixTheme.background,
        title: const Text('服务条款'),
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
          tosText,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: NavixTheme.textPrimary,
                height: 1.6,
              ),
        ),
      ),
    );
  }
}
