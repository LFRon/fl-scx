import 'dart:convert';
import 'dart:io';

import 'scx_detection.dart';

/// 单个组件的版本检查状态。
enum ScxVersionState {
  /// 已安装版本不低于可用最新版本。
  upToDate,

  /// 存在可更新的新版本。
  updateAvailable,

  /// 版本信息缺失，无法判定。
  unknown,
}

/// 单个组件（crate）的版本检查结果。
class ScxComponentCheck {
  const ScxComponentCheck({
    required this.name,
    this.installedVersion,
    this.latestVersion,
    this.state = ScxVersionState.unknown,
  });

  /// crate 名（如 `scx_loader`）。
  final String name;

  /// 已安装版本（无法读取时为 null）。
  final String? installedVersion;

  /// crates.io 中的最新版本（无法读取时为 null）。
  final String? latestVersion;

  final ScxVersionState state;
}

/// 一次更新检查的完整结果。
class ScxUpdateReport {
  const ScxUpdateReport({this.components = const [], this.note});

  final List<ScxComponentCheck> components;

  /// 附加说明（如未找到二进制、crates.io 不可达等）。
  final String? note;

  /// 是否存在任一组件可更新。
  bool get hasUpdate =>
      components.any((c) => c.state == ScxVersionState.updateAvailable);
}

/// 基于已安装二进制与 crates.io 的版本检查。
///
/// 不判断安装方式或来源：系统包、Fedora COPR、AUR、cargo 或手动编译
/// 只要二进制位于搜索目录中即可参与检查。
class ScxUpdateService {
  /// 检查的组件（crate / 二进制名一致）。
  static const managedComponents = <String>['scx_loader', 'scx_lavd', 'scxctl'];

  static const _httpTimeout = Duration(seconds: 20);
  static const _userAgent = 'fl-scx-update-check';

  /// 执行一次更新检查；[onProgress] 回传阶段文本。
  Future<ScxUpdateReport> check({void Function(String)? onProgress}) async {
    onProgress?.call('正在读取已安装的版本…');
    final installed = await _binaryVersions(managedComponents);
    if (installed.isEmpty) {
      return const ScxUpdateReport(
        note: '未找到 scx_loader、scx_lavd 或 scxctl 可执行文件。',
      );
    }

    onProgress?.call('正在查询 crates.io 最新版本…');
    final latest = await _fetchLatestCrateVersions(installed.keys.toList());
    final components = <ScxComponentCheck>[
      for (final entry in installed.entries)
        buildComponent(
          name: entry.key,
          installed: entry.value,
          latest: latest[entry.key],
        ),
    ];
    return ScxUpdateReport(
      components: components,
      note: latest.values.every((value) => value == null)
          ? '无法连接 crates.io（含国内镜像），请检查网络后重试。'
          : null,
    );
  }

  /// 尝试用二进制 `--version` 读取已安装版本。
  Future<Map<String, String>> _binaryVersions(List<String> names) async {
    final result = <String, String>{};
    for (final name in names) {
      final path = _findBinary(name);
      if (path == null) {
        continue;
      }
      try {
        final run = await Process.run(path, [
          '--version',
        ]).timeout(const Duration(seconds: 5));
        final version = parseBinVersion('${run.stdout}\n${run.stderr}');
        if (version != null) {
          result[name] = version;
        }
      } catch (_) {
        // 二进制不支持 --version 时忽略该组件。
      }
    }
    return result;
  }

  static String? _findBinary(String name) {
    for (final dir in ScxDetection.searchDirs()) {
      final path = '$dir/$name';
      if (File(path).existsSync()) {
        return path;
      }
    }
    return null;
  }

  /// 读取 crates.io 最新稳定版本；优先 rsproxy sparse 索引，
  /// 失败后回退官方 API。
  Future<Map<String, String?>> _fetchLatestCrateVersions(
    List<String> names,
  ) async {
    final result = <String, String?>{};
    for (final name in names) {
      result[name] =
          await _fetchFromSparseIndex(name) ?? await _fetchFromCratesIo(name);
    }
    return result;
  }

  Future<String?> _fetchFromSparseIndex(String name) async {
    final text = await _httpGetText(
      Uri.parse('https://rsproxy.cn/index/${sparseIndexPath(name)}'),
    );
    return text == null ? null : parseSparseIndexLatest(text);
  }

  Future<String?> _fetchFromCratesIo(String name) async {
    final text = await _httpGetText(
      Uri.parse('https://crates.io/api/v1/crates/$name'),
    );
    return text == null ? null : parseCratesIoLatest(text);
  }

  Future<String?> _httpGetText(Uri uri) async {
    final client = HttpClient()..connectionTimeout = _httpTimeout;
    try {
      final request = await client.getUrl(uri).timeout(_httpTimeout);
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      final response = await request.close().timeout(_httpTimeout);
      if (response.statusCode != HttpStatus.ok) {
        return null;
      }
      return await response
          .transform(utf8.decoder)
          .join()
          .timeout(_httpTimeout);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  // ── 解析与比对（纯函数，供测试） ────────────────────────────────────

  static ScxComponentCheck buildComponent({
    required String name,
    String? installed,
    String? latest,
  }) => ScxComponentCheck(
    name: name,
    installedVersion: installed,
    latestVersion: latest,
    state: versionState(installed, latest),
  );

  /// 根据已安装与最新版本判断状态。
  static ScxVersionState versionState(String? installed, String? latest) {
    if (installed == null ||
        latest == null ||
        installed.isEmpty ||
        latest.isEmpty) {
      return ScxVersionState.unknown;
    }
    return compareScxVersions(installed, latest) >= 0
        ? ScxVersionState.upToDate
        : ScxVersionState.updateAvailable;
  }

  /// 比较版本号（兼容 `1.1.4`、`1.1.4-1`、`1:1.1.4~rc1` 等写法）。
  ///
  /// 返回负数表示 [a] 更早，0 相等，正数表示 [a] 更新；数字段按数值比较，
  /// `~` 前缀段（预发布）排在任何对应段之前。
  static int compareScxVersions(String a, String b) {
    final left = _versionParts(a);
    final right = _versionParts(b);
    final length = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final x = i < left.length ? left[i] : _VersionPart.zero;
      final y = i < right.length ? right[i] : _VersionPart.zero;
      final cmp = x.compareTo(y);
      if (cmp != 0) {
        return cmp;
      }
    }
    return 0;
  }

  static List<_VersionPart> _versionParts(String version) {
    final body = version.contains(':')
        ? version.substring(version.indexOf(':') + 1)
        : version;
    final parts = <_VersionPart>[];
    for (final match in RegExp(r'(\d+)|([A-Za-z~]+)').allMatches(body)) {
      final digits = match.group(1);
      parts.add(
        digits != null
            ? _VersionPart(int.parse(digits), null)
            : _VersionPart(null, match.group(2)),
      );
    }
    return parts;
  }

  /// sparse 索引路径（crate 名均为小写）。
  static String sparseIndexPath(String name) {
    final lower = name.toLowerCase();
    if (lower.length == 1) {
      return '1/$lower';
    }
    if (lower.length == 2) {
      return '2/$lower';
    }
    if (lower.length == 3) {
      return '3/${lower[0]}/$lower';
    }
    return '${lower.substring(0, 2)}/${lower.substring(2, 4)}/$lower';
  }

  /// sparse 索引内容（每行一个版本的 JSON）里的最高非 yank 版本。
  static String? parseSparseIndexLatest(String indexText) {
    String? best;
    for (final line in indexText.split('\n')) {
      if (line.trim().isEmpty) {
        continue;
      }
      try {
        final data = jsonDecode(line) as Map<String, dynamic>;
        if (data['yanked'] == true) {
          continue;
        }
        final version = data['vers'] as String?;
        if (version == null) {
          continue;
        }
        if (best == null || compareScxVersions(version, best) > 0) {
          best = version;
        }
      } catch (_) {
        // 忽略无法解析的行。
      }
    }
    return best;
  }

  /// crates.io API 响应里的稳定版最新版本。
  static String? parseCratesIoLatest(String jsonText) {
    try {
      final data = jsonDecode(jsonText) as Map<String, dynamic>;
      final crate = data['crate'] as Map<String, dynamic>?;
      return (crate?['max_stable_version'] as String?) ??
          (crate?['newest_version'] as String?);
    } catch (_) {
      return null;
    }
  }

  /// 从 `--version` 输出中提取形如 `x.y.z` 的版本号。
  static String? parseBinVersion(String output) =>
      RegExp(r'(\d+\.\d+\.\d+)').firstMatch(output)?.group(1);
}

/// 版本号中的一段：数字段或字母段（`~rc` 等预发布前缀）。
class _VersionPart implements Comparable<_VersionPart> {
  const _VersionPart(this.number, this.text);

  final int? number;
  final String? text;

  static const zero = _VersionPart(0, null);

  @override
  int compareTo(_VersionPart other) {
    final a = number;
    final b = other.number;
    if (a != null && b != null) {
      return a.compareTo(b);
    }
    if (a != null) {
      // 数字段排在字母段之后；`~` 前缀段最小。
      return other.text!.startsWith('~') ? 1 : -1;
    }
    if (b != null) {
      return text!.startsWith('~') ? -1 : 1;
    }
    return text!.compareTo(other.text!);
  }
}
