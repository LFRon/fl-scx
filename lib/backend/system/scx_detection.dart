import 'dart:io';

/// scx / scx-loader 的运行环境探测（全部只读，不负责安装）。
class ScxDetection {
  /// 已知的调度器二进制名（兼容 1.1.x 与 1.2.x 两代内置列表）。
  static const schedulerNames = <String>[
    'scx_beerland',
    'scx_bpfland',
    'scx_cake',
    'scx_cosmos',
    'scx_eevdf',
    'scx_flash',
    'scx_flow',
    'scx_forge',
    'scx_lavd',
    'scx_mlfq',
    'scx_pandemonium',
    'scx_p2dq',
    'scx_rburst',
    'scx_reevdf',
    'scx_rlocal',
    'scx_rustland',
    'scx_rusty',
    'scx_rvtime',
    'scx_tickless',
  ];

  /// scx-loader 侧可执行文件（守护进程与命令行客户端）。
  static const loaderNames = <String>['scx_loader', 'scxctl'];

  /// 二进制候选目录。
  static const binaryDirs = <String>['/usr/bin', '/usr/local/bin'];

  /// apt 安装的软件包。
  static const aptPackages = <String>['scx-scheds', 'scx-loader'];

  /// dpkg 状态库路径（世界可读，无需授权即可读取）。
  static const dpkgStatusPath = '/var/lib/dpkg/status';

  /// 二进制查找目录（含用户级 cargo 安装位置）。
  static List<String> searchDirs() {
    final dirs = <String>[...binaryDirs];
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      dirs.add('$home/.cargo/bin');
    }
    return dirs;
  }

  /// [dirs] 中是否存在 [names] 里的任一可执行文件。
  static bool hasAnyBinary(Iterable<String> dirs, Iterable<String> names) {
    for (final dir in dirs) {
      for (final name in names) {
        if (File('$dir/$name').existsSync()) {
          return true;
        }
      }
    }
    return false;
  }

  /// 统一判定 scx 运行环境是否已安装：
  /// scx-loader 可用（D-Bus 已响应或可执行文件存在）且至少有一个调度器。
  static bool isInstalled({
    required bool daemonAvailable,
    Iterable<String>? dirs,
  }) {
    final search = dirs ?? searchDirs();
    final loader = daemonAvailable || hasAnyBinary(search, loaderNames);
    return loader && hasAnyBinary(search, schedulerNames);
  }

  /// 判断 dpkg 状态文本中 [package] 是否已正确安装
  /// （`Status: install ok installed`）。
  static bool dpkgPackageInstalled(String dpkgStatusText, String package) {
    for (final block in dpkgStatusText.split('\n\n')) {
      String? name;
      var installed = false;
      for (final line in block.split('\n')) {
        if (line.startsWith('Package: ')) {
          name = line.substring('Package: '.length).trim();
        } else if (line.startsWith('Status: ')) {
          installed =
              line.substring('Status: '.length).trim() ==
              'install ok installed';
        }
      }
      if (name == package) {
        return installed;
      }
    }
    return false;
  }

  /// 判断 dpkg 状态文本中 [package] 已安装时的版本号；
  /// 未安装或缺少 Version 字段时返回 null。
  static String? dpkgPackageVersion(String dpkgStatusText, String package) {
    for (final block in dpkgStatusText.split('\n\n')) {
      String? name;
      String? status;
      String? version;
      for (final line in block.split('\n')) {
        if (line.startsWith('Package: ')) {
          name = line.substring('Package: '.length).trim();
        } else if (line.startsWith('Status: ')) {
          status = line.substring('Status: '.length).trim();
        } else if (line.startsWith('Version: ')) {
          version = line.substring('Version: '.length).trim();
        }
      }
      if (name == package) {
        return status == 'install ok installed' ? version : null;
      }
    }
    return null;
  }
}
