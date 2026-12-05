import 'dart:io';

/// Check repository source, including new files, without visiting ignored SDK
/// dependencies under native build directories.
Future<void> main() async {
  final inventory = await Process.run('git', [
    'ls-files',
    '--cached',
    '--others',
    '--exclude-standard',
    '-z',
    '--',
    '*.dart',
  ]);
  if (inventory.exitCode != 0) {
    stderr.write(inventory.stderr);
    exitCode = inventory.exitCode;
    return;
  }
  final paths =
      (inventory.stdout as String)
          .split('\x00')
          .where((path) => path.isNotEmpty && File(path).existsSync())
          .toSet()
          .toList()
        ..sort();
  if (paths.isEmpty) {
    stderr.writeln('No repository Dart source files were found.');
    exitCode = 1;
    return;
  }
  final result = await Process.run(Platform.resolvedExecutable, [
    'format',
    '--output=none',
    '--set-exit-if-changed',
    ...paths,
  ]);
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  exitCode = result.exitCode;
}
