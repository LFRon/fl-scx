import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:yaru/yaru.dart';

import '../../../backend/app_state.dart';
import '../../../widgets/backend_info_box.dart';

/// scx 未检测到时的提示页：应用只做状态展示与控制，不负责安装。
class ScxNotInstalledView extends GetView<ScxAppState> {
  const ScxNotInstalledView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Obx(() {
      final kernelSupported = controller.snapshot.value.kernelState.isNotEmpty;

      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            '未检测到 scx',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '未找到 scx 调度器或 scx-loader。本应用不再负责安装 scx 与 '
            'scx-loader，也不会修改系统软件包。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          const BackendInfoBox(
            title: '未检测到 scx / scx-loader',
            message:
                '请通过系统包管理器或手动编译安装 scx-scheds / scx-loader；'
                '安装并启动 scx_loader 服务后，本应用会自动检测到。',
            type: YaruInfoType.danger,
            icon: Icon(Icons.warning_amber_rounded),
          ),
          if (!kernelSupported) ...[
            const SizedBox(height: 16),
            const BackendInfoBox(
              title: '当前内核未提供 sched_ext',
              message:
                  '未找到 /sys/kernel/sched_ext。即使安装调度器，也可能无法在当前'
                  '内核上运行；请确认内核版本与 sched_ext 支持情况。',
              type: YaruInfoType.warning,
            ),
          ],
        ],
      );
    });
  }
}
