import 'package:flutter/material.dart';

/// 申请理由输入页。
/// - [initialReason]：从 data.reason 读取初始值（返回后草稿保留的来源）。
/// - [onDraftChange]：每次输入变化时调用，步骤注入此回调将草稿写入 data.reason。
///   back 不携带数据；草稿已通过回调持续写入 session data，无需在 pop 时读取。
/// 系统返回 pop(null)，由适配层识别为 back，页面本身不处理返回逻辑。
class RequestComposePage extends StatefulWidget {
  final String? initialReason;
  final void Function(String)? onDraftChange;

  const RequestComposePage({
    super.key,
    this.initialReason,
    this.onDraftChange,
  });

  @override
  State<RequestComposePage> createState() => _RequestComposePageState();
}

class _RequestComposePageState extends State<RequestComposePage> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialReason ?? '');
    // 每次输入变化写入草稿（session data 通过注入的回调更新）
    _controller.addListener(_onChanged);
  }

  void _onChanged() {
    widget.onDraftChange?.call(_controller.text);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('发送好友申请')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              key: const Key('reason_field'),
              controller: _controller,
              decoration: const InputDecoration(hintText: '申请理由'),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              key: const Key('send_btn'),
              onPressed: () =>
                  Navigator.of(context).pop(_controller.text),
              child: const Text('发送'),
            ),
          ],
        ),
      ),
    );
  }
}
