import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:yaru/yaru.dart';

import '../../widgets/backend_info_box.dart';
import 'schedulers_controller.dart';
import 'widgets/scheduler_detail_pane.dart';
import 'widgets/scheduler_list_pane.dart';

/// 调度器页：左侧选择调度器，右侧配置模式与参数并应用。
class SchedulersPage extends StatelessWidget {
  const SchedulersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SchedulersController>();
    final app = controller.app;

    return YaruDetailPage(
      // 详情区标题栏承担窗口标题栏角色（窗口控制按钮在窗口右上角）。
      appBar: YaruWindowTitleBar(
        leading: Navigator.of(context).canPop() ? const YaruBackButton() : null,
        title: const Text('调度器'),
      ),
      body: Column(
        children: [
          Obx(() {
            final snapshot = app.snapshot.value;
            if (snapshot.daemonAvailable) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.all(16),
              child: BackendInfoBox(
                message:
                    snapshot.errorMessage ?? '无法连接 scx_loader，暂时无法切换调度器',
              ),
            );
          }),
          Expanded(
            child: Obx(() {
              final snapshot = app.snapshot.value;
              final selected = controller.selected.value;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 280,
                    child: SchedulerListPane(
                      schedulers: snapshot.supportedSchedulers,
                      selected: selected,
                      runningScheduler: snapshot.schedulerRunning
                          ? snapshot.currentScheduler
                          : null,
                      daemonAvailable: snapshot.daemonAvailable,
                      onSelect: controller.select,
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    // 子页面切换沿用 Yaru 原生路由过渡：内嵌声明式
                    // Navigator 并指定 YaruPageTransitionsTheme.vertical，
                    // 与 YaruMasterDetailPage 的页面切换动画完全一致
                    // （旧页面淡出先露出背景色，新页面自下方滑入）。
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        pageTransitionsTheme: YaruPageTransitionsTheme.vertical,
                      ),
                      child: Navigator(
                        onDidRemovePage: (page) {},
                        pages: [
                          if (selected == null)
                            const MaterialPage(
                              key: ValueKey('scheduler-detail-empty'),
                              child: Center(child: Text('请选择一个调度器')),
                            )
                          else
                            MaterialPage(
                              key: ValueKey(selected),
                              child: SchedulerDetailPane(
                                controller: controller,
                                scheduler: selected,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}
