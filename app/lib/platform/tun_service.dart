import 'dart:convert';
import 'dart:io';

/// Outcome of installing or uninstalling the desktop `amirvpn-tun` service.
sealed class TunServiceResult {
  const TunServiceResult();
}

class TunServiceDone extends TunServiceResult {
  const TunServiceDone();
}

/// The user declined the OS elevation/UAC prompt (exit code 3).
class TunServiceCancelled extends TunServiceResult {
  const TunServiceCancelled();
}

class TunServiceFailed extends TunServiceResult {
  const TunServiceFailed(this.error);

  final String error;
}

/// Controls the standalone desktop TUN service binary (`amirvpn-tun(.exe)`),
/// which sits beside `amirvpn-core(.exe)`.
///
/// Running `install` requests administrator privileges itself (UAC on Windows,
/// polkit on Linux) and registers/starts the service. Exit codes:
/// - `0`: success
/// - `3`: cancelled by user
/// - other: failure (stderr message)
class TunService {
  const TunService(this.executable);

  final String executable;

  /// Candidate binary paths for `amirvpn-tun` relative to the app executable
  /// directory: `core/amirvpn-tun(.exe)` first, then `amirvpn-tun(.exe)`.
  static List<String> candidateTunPaths(
    String executableDir, {
    required bool isWindows,
  }) {
    final sep = isWindows ? r'\' : '/';
    final binaryName = isWindows ? 'amirvpn-tun.exe' : 'amirvpn-tun';
    return <String>[
      '$executableDir${sep}core$sep$binaryName',
      '$executableDir$sep$binaryName',
    ];
  }

  /// Resolves the `amirvpn-tun` binary beside the running desktop app.
  static TunService? findBesideApp() {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = candidateTunPaths(
      exeDir,
      isWindows: Platform.isWindows,
    );
    for (final path in candidates) {
      if (File(path).existsSync()) {
        return TunService(path);
      }
    }
    return null;
  }

  Future<TunServiceResult> install({String? prompt}) => _run('install', prompt);

  Future<TunServiceResult> uninstall({String? prompt}) =>
      _run('uninstall', prompt);

  Future<TunServiceResult> _run(String command, String? prompt) async {
    if (!File(executable).existsSync()) {
      return TunServiceFailed('$executable is missing');
    }
    try {
      final result = await Process.run(
        executable,
        <String>[
          command,
          if (Platform.isMacOS && prompt != null) ...<String>[
            '-prompt',
            prompt,
          ],
        ],
        stderrEncoding: utf8,
        stdoutEncoding: utf8,
      );
      return switch (result.exitCode) {
        0 => const TunServiceDone(),
        3 => const TunServiceCancelled(),
        _ => TunServiceFailed(
            _firstLine(
              result.stderr as String? ?? '',
              'exit code ${result.exitCode}',
            ),
          ),
      };
    } on ProcessException catch (e) {
      return TunServiceFailed(e.message);
    }
  }

  static String _firstLine(String text, String fallback) {
    final line = text.trim().split('\n').first.trim();
    final cleaned = line.replaceFirst(RegExp(r'^amirvpn-tun:\s*'), '');
    return cleaned.isEmpty ? fallback : cleaned;
  }
}
