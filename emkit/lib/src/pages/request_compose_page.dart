import 'package:flutter/material.dart';

import '../flow_context.dart';
import '../step_result.dart';

/// 申请理由输入页：一个输入框（初始值取 ctx.data['reason']），按钮"发送" → ok(reason)。
/// 系统返回时保存当前草稿到 ctx.data['reason'] → back。
class RequestComposePage extends StatefulWidget {
  final FlowContext ctx;

  const RequestComposePage({super.key, required this.ctx});

  @override
  State<RequestComposePage> createState() => _RequestComposePageState();
}

class _RequestComposePageState extends State<RequestComposePage> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    // 初始值来自 ctx（返回后数据保留的关键）
    final saved = widget.ctx.data['reason'] as String? ?? '';
    _controller = TextEditingController(text: saved);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _saveDraftAndBack() {
    widget.ctx.data['reason'] = _controller.text; // 保存草稿
    Navigator.of(context).pop(StepResult.back);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<dynamic>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _saveDraftAndBack();
        }
      },
      child: Scaffold(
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
                onPressed: () {
                  Navigator.of(context)
                      .pop(StepResult.ok(_controller.text));
                },
                child: const Text('发送'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
