import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:yaru/yaru.dart';

import '../../app/app_font.dart';
import '../../backend/system/scx_update_service.dart';
import '../../widgets/button_styles.dart';
import '../../widgets/status_chip.dart';
import 'update_controller.dart';

/// 更新检查页：展示 scx 的安装方式，并比对软件源 / crates.io 的可用版本。
///
/// 本应用只负责检查版本，不负责安装或更新 scx / scx-loader；发现更新时
/// 仅提示用户通过系统包管理器或 cargo 手动升级。
class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key});

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  final controller = Get.find<UpdateController>();

  @override
  void initState() {
    super.initState();
    controller.ensureChecked();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return YaruDetailPage(
      // 详情区标题栏承担窗口标题栏角色（窗口控制按钮在窗口右上角）。
      appBar: YaruWindowTitleBar(
        leading: Navigator.of(context).canPop() ? const YaruBackButton() : null,
        title: const Text('更新检查'),
      ),
      body: Obx(() {
        final report = controller.report.value;
        final busy = controller.busy.value;
        final error = controller.error.value;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                FilledButton.icon(
                  style: kClickableButtonStyle,
                  onPressed: busy ? null : controller.check,
                  icon: busy ? _spinner : const Icon(YaruIcons.refresh),
                  label: const Text('检查更新'),
                ),
                if (report != null && report.hasUpdate) ...[
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    style: kClickableButtonStyle,
                    onPressed: () => _showUpdateHint(context, report),
                    icon: const Icon(YaruIcons.question),
                    label: const Text('如何更新'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            if (error != null)
              YaruSection(
                headline: const Text('更新检查'),
                child: YaruListTile(
                  leading: const Icon(Icons.error_outline),
                  title: const Text('检查失败'),
                  subtitle: Text(error),
                ),
              )
            else if (report == null)
              // 检查进行中：只显示加载指示，不展示多余文字。
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 64),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else ...[
              YaruSection(
                headline: const Text('安装方式'),
                child: YaruListTile(
                  leading: Icon(_methodIcon(report.setup)),
                  title: const Text('安装方式'),
                  subtitle: Text(_methodHint(report.setup)),
                  trailing: StatusChip(
                    label: _methodLabel(report.setup),
                    color: report.setup == ScxSetupKind.unknown
                        ? theme.colorScheme.outline
                        : theme.colorScheme.primary,
                  ),
                ),
              ),
              if (report.setup != ScxSetupKind.unknown) ...[
                const SizedBox(height: 16),
                YaruSection(
                  headline: const Text('版本检查'),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final component in report.components)
                        YaruListTile(
                          leading: Icon(_componentIcon(component.name)),
                          title: Text(_componentLabel(component.name)),
                          subtitle: Text(_versionText(report, component)),
                          trailing: _stateChip(context, component.state),
                        ),
                      if (report.note != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                          child: Text(
                            report.note!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        );
      }),
    );
  }

  /// 只提示用户手动升级，不执行任何安装或更新命令。
  Future<void> _showUpdateHint(BuildContext context, ScxUpdateReport report) =>
      showDialog<void>(
        context: context,
        builder: (_) => _ManualUpdateDialog(report: report),
      );

  /// 安装方式图标。
  IconData _methodIcon(ScxSetupKind kind) => switch (kind) {
    ScxSetupKind.systemRepo => YaruIcons.download,
    ScxSetupKind.cargo => YaruIcons.terminal,
    ScxSetupKind.unknown => YaruIcons.question,
  };

  /// 安装方式标签。
  String _methodLabel(ScxSetupKind kind) => switch (kind) {
    ScxSetupKind.systemRepo => '系统源安装',
    ScxSetupKind.cargo => '通过 cargo 安装',
    ScxSetupKind.unknown => '未知',
  };

  /// 安装方式说明。
  String _methodHint(ScxSetupKind kind) => switch (kind) {
    ScxSetupKind.systemRepo => '由系统软件包安装（scx-scheds、scx-loader），升级请通过系统软件源进行。',
    ScxSetupKind.cargo => '由 cargo 编译安装（crates.io）；本应用只检查版本，不执行安装或更新。',
    ScxSetupKind.unknown => '未能识别 scx 的安装方式，无法自动检查更新。',
  };

  /// 组件名称（软件包 / crate）对应的中文说明。
  String _componentLabel(String name) => switch (name) {
    'scx-scheds' => '调度器套件（scx-scheds）',
    'scx-loader' => '加载器（scx-loader）',
    'scx_loader' => '加载器（scx_loader）',
    'scx_lavd' => '调度器（scx_lavd）',
    'scxctl' => '命令行工具（scxctl）',
    _ => name,
  };

  /// 组件图标。
  IconData _componentIcon(String name) => switch (name) {
    'scx-scheds' || 'scx_lavd' => YaruIcons.ordered_list_new,
    'scx-loader' || 'scx_loader' => YaruIcons.gear,
    'scxctl' => YaruIcons.terminal,
    _ => YaruIcons.download,
  };

  /// 版本明细行：已安装版本与可用最新版本。
  String _versionText(ScxUpdateReport report, ScxComponentCheck component) {
    final latestLabel = report.setup == ScxSetupKind.systemRepo
        ? '软件源最新'
        : 'crates.io 最新';
    final installed = component.installedVersion ?? '未知';
    final latest = component.latestVersion ?? '未知';
    return '已安装 $installed · $latestLabel $latest';
  }

  /// 版本状态标签。
  Widget _stateChip(BuildContext context, ScxVersionState state) {
    final colors = YaruColors.of(context);
    return switch (state) {
      ScxVersionState.upToDate => StatusChip(
        label: '已是最新',
        color: StatusChip.successColor(context),
      ),
      ScxVersionState.updateAvailable => StatusChip(
        label: '可更新',
        color: colors.warning,
      ),
      ScxVersionState.unknown => StatusChip(
        label: '未知',
        color: Theme.of(context).colorScheme.outline,
      ),
    };
  }
}

/// 手动更新指南：本应用不再执行安装或更新，只给出可复制的操作步骤。
class _ManualUpdateDialog extends StatelessWidget {
  const _ManualUpdateDialog({required this.report});

  final ScxUpdateReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outdated = <String>[
      for (final component in report.components)
        if (component.state == ScxVersionState.updateAvailable)
          '${component.name}（${component.installedVersion} → '
              '${component.latestVersion}）',
    ];
    final isCargo = report.setup == ScxSetupKind.cargo;
    final width = MediaQuery.sizeOf(context).width;
    final contentWidth = width < 760 ? width - 120 : 680.0;

    return AlertDialog(
      title: const Text('如何更新'),
      content: SizedBox(
        width: contentWidth,
        child: SingleChildScrollView(
          child: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('检测到以下可用更新：', style: theme.textTheme.bodyMedium),
                const SizedBox(height: 4),
                for (final item in outdated)
                  Text(
                    '• $item',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 18),
                _GuideSection(
                  title: '1. 更新前：停止旧进程',
                  description:
                      '先停止当前调度器和 scx_loader 服务，避免更新后旧进程继续运行旧版本。'
                      '如果服务不存在或未启用，systemctl 命令可以跳过。',
                  commands: const [
                    'scxctl stop',
                    'sudo systemctl stop scx_loader',
                  ],
                ),
                _GuideSection(
                  title: isCargo ? '2. 通过 cargo 更新' : '2. 通过系统软件源更新',
                  description: isCargo
                      ? (report.cargoUserLevel
                            ? '当前检测到用户级 cargo 安装（~/.cargo/bin）。如果 scx_loader '
                                  '由系统服务启动，它通常使用 /usr/bin 下的系统级二进制，'
                                  '仅更新用户级安装不会影响该服务。'
                            : '当前检测到系统级 cargo 安装，更新后会写入 /usr/bin。')
                      : '当前是系统软件包安装，请使用系统包管理器升级；'
                            '不要再用 cargo 覆盖同一批系统文件。',
                  commands: isCargo
                      ? [
                          report.cargoUserLevel
                              ? 'cargo install --force ${ScxUpdateService.cargoCrates.join(' ')}'
                              : 'sudo cargo install --force --root /usr '
                                    '${ScxUpdateService.cargoCrates.join(' ')}',
                        ]
                      : const [
                          'sudo apt update',
                          'sudo apt install --only-upgrade scx-scheds scx-loader',
                        ],
                ),
                _GuideSection(
                  title: '3. 重启服务',
                  description:
                      '让 systemd/D-Bus 重新加载新的 scx_loader 二进制。'
                      '如果服务未安装或未启用，可跳过这一步。',
                  commands: const ['sudo systemctl restart scx_loader'],
                ),
                _GuideSection(
                  title: '4. 验证版本与运行状态',
                  description:
                      '确认二进制版本、服务状态和内核实际运行的调度器都已更新。'
                      '如果 /sys/kernel/sched_ext/root/ops 为空，说明当前没有调度器在运行。',
                  commands: const [
                    'scx_loader --version',
                    'scx_lavd --version',
                    'scxctl --version',
                    'systemctl status scx_loader --no-pager',
                    'cat /sys/kernel/sched_ext/root/ops',
                  ],
                ),
                _GuideSection(
                  title: '5. 恢复调度器',
                  description:
                      '更新完成后回到本应用的“调度器”页，重新选择并应用更新前使用的'
                      '调度器和模式；如果使用开机默认配置，请确认 '
                      '/etc/scx_loader/config.toml 仍符合新版本。',
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '注意：不要混用系统包与 cargo 安装。系统源安装请只用系统包管理器，'
                    'cargo 安装也不要手工删除系统包文件。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          style: kClickableButtonStyle,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('知道了'),
        ),
      ],
    );
  }
}

/// 指南中的一个步骤。
class _GuideSection extends StatelessWidget {
  const _GuideSection({
    required this.title,
    required this.description,
    this.commands = const <String>[],
  });

  final String title;
  final String description;
  final List<String> commands;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final command in commands) _GuideCommand(command: command),
        ],
      ),
    );
  }
}

/// 可选中复制的命令块。
class _GuideCommand extends StatelessWidget {
  const _GuideCommand({required this.command});

  final String command;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: SelectableText(
        command,
        style: theme.textTheme.bodySmall?.copyWith(
          fontFamily: 'monospace',
          fontFamilyFallback: const [kAppFontFamily],
          height: 1.4,
        ),
      ),
    );
  }
}

const _spinner = SizedBox(
  width: 16,
  height: 16,
  child: CircularProgressIndicator(strokeWidth: 2),
);
