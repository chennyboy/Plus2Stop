import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'backup.dart';
import 'chrome.dart';
import 'edits.dart';
import 'jobs.dart';
import 'library/catalog.dart';

class CatalogCare extends StatefulWidget {
  final Vault vault;
  final Catalog? catalog;
  final EditBook? book;
  final PhotoJobs? jobs;
  final VoidCallback switched;
  final VoidCallback close;
  const CatalogCare({
    super.key,
    required this.vault,
    required this.switched,
    required this.close,
    this.catalog,
    this.book,
    this.jobs,
  });
  @override
  State<CatalogCare> createState() => _CatalogCareState();
}

class _CatalogCareState extends State<CatalogCare> {
  bool running = false, stop = false, scanning = false, failed = false;
  String status = '';
  final problems = <int, String>{};
  Vault get vault => widget.vault;
  bool get recovery => widget.catalog == null;
  Future<void> _run(Future<void> Function() job) async {
    if (running) return;
    setState(() {
      running = true;
      failed = stop = false;
      status = '';
    });
    try {
      await job();
    } catch (e) {
      failed = true;
      status = '$e';
    } finally {
      if (mounted) {
        setState(() {
          running = scanning = false;
        });
      }
    }
  }

  Future<bool> _confirm(String title, String description, String label) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SizedBox(width: 440, child: Text(description, style: text)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(label),
            ),
          ],
        ),
      ) ==
      true;
  Future<void> _save({bool external = false}) async {
    final folder = external
        ? await FilePicker.platform.getDirectoryPath(
            dialogTitle: 'Choose backup destination',
          )
        : null;
    if (!mounted || external && folder == null) return;
    setState(() => status = 'Creating and checking both databases…');
    final dest = await vault.save(
      widget.catalog!,
      widget.book!,
      parent: folder == null ? null : Directory(folder),
    );
    status = 'Verified backup  ·  ${dest.path}';
  }

  Future<void> _restore({Directory? from, bool previous = false}) async {
    final path = previous
        ? vault.previous
        : from?.path ??
              await FilePicker.platform.getDirectoryPath(
                dialogTitle: 'Choose a trusted Plus2Stop backup folder',
              );
    if (path == null || !mounted) return;
    final ok = await _confirm(
      previous ? 'Return to previous catalog?' : 'Restore as a new catalog?',
      '$path\n\n${previous ? 'Switch back without merging changes.' : 'Only use your own trusted backup. Both databases will be checked and copied into a separate catalog. Previews rebuild from available originals.'} Your current files stay in place. Pending exports reopen paused.',
      previous ? 'Switch catalog' : 'Verify and restore',
    );
    if (!ok || !mounted) return;
    setState(() => status = 'Checking catalog…');
    final target = previous
        ? path
        : (await vault.restore(Directory(path))).path;
    if (!mounted) return;
    vault.activate(target, previous: recovery ? null : vault.active);
    widget.switched();
  }

  Future<void> _check() async {
    final items = widget.catalog!.photos;
    problems.clear();
    scanning = true;
    int checked = 0;
    for (final photo in items) {
      if (stop || !mounted) break;
      if (checked % 10 == 0) {
        setState(
          () => status = 'Checking originals  ·  $checked / ${items.length}',
        );
      }
      try {
        if (!await File(photo.path).exists()) {
          problems[photo.id] = 'Missing or offline';
        } else if (photo.digest == null) {
          problems[photo.id] = 'Identity not recorded';
        } else {
          await widget.jobs!.verify(photo);
        }
      } catch (e) {
        problems[photo.id] = e.toString().contains('differ')
            ? 'Contents changed'
            : 'Cannot read original';
      }
      checked++;
    }
    status =
        '${stop ? 'Stopped' : 'Checked'}  ·  $checked of ${items.length} photos  ·  ${problems.length} need review';
  }

  Future<void> _fix(Photo photo) async {
    final legacy = photo.digest == null;
    if (legacy && !await File(photo.path).exists()) {
      status =
          'No saved identity. Reconnect the drive or restore the original path before confirming.';
      return;
    }
    final path = legacy
        ? photo.path
        : (await FilePicker.platform.pickFiles(
            dialogTitle: 'Locate ${photo.name}',
            type: FileType.custom,
            allowedExtensions: formats.split(' '),
          ))?.files.single.path;
    if (!mounted || path == null) return;
    final ok = await _confirm(
      legacy ? 'Trust current file?' : 'Reconnect ${photo.name}?',
      '$path\n\n${legacy ? 'This older entry has no fingerprint. Confirm only if you recognize this file as the original. This sets its identity for future checks.' : 'Only identical file bytes will be accepted. Edits and ratings stay with this photo. Existing queued exports retain their saved paths.'}',
      legacy ? 'Record identity' : 'Verify and relink',
    );
    if (!mounted || !ok) return;
    await widget.jobs!.relink(photo, path, trustCurrent: legacy);
    problems.remove(photo.id);
    status =
        '${legacy ? 'Recorded identity' : 'Reconnected'}  ·  ${p.basename(path)}';
  }

  String _stamp(Directory dir) {
    final stamp = p
        .basename(dir.path)
        .replaceFirst(RegExp(r'^(Plus2Stop|LumaForge)-'), '')
        .split('.')
        .first;
    final parts = stamp.split('T');
    return parts.length == 2
        ? '${parts.first}   ·   ${parts.last.replaceAll('-', ':')}'
        : stamp;
  }

  Widget _row(
    IconData icon,
    String label,
    String detail,
    String button,
    Future<void> Function() job, {
    bool primary = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Icon(icon, size: 19, color: gold),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: text.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                detail,
                style: small,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        gap,
        if (primary)
          FilledButton(
            onPressed: running ? null : () => _run(job),
            child: Text(button),
          )
        else
          OutlinedButton(
            onPressed: running ? null : () => _run(job),
            child: Text(button),
          ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final recent = vault.recent;
    final ids = problems.keys.toList();
    return PopScope(
      canPop: !running,
      child: AlertDialog(
        title: Text(recovery ? 'Recover a catalog' : 'Catalog care'),
        content: SizedBox(
          width: 585,
          height: 418,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!recovery)
                Text(
                  '${widget.catalog!.photos.length} photos   ·   ${vault.active}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: small,
                ),
              if (running)
                const LinearProgressIndicator(minHeight: 2)
              else
                const SizedBox(height: 2),
              Expanded(
                child: ListView.builder(
                  itemCount: 1 + ids.length,
                  itemBuilder: (context, index) {
                    if (index > 0) {
                      final id = ids[index - 1];
                      final photo = widget.catalog!.byId(id)!;
                      return _row(
                        LucideIcons.triangleAlert,
                        '${photo.name}   ·   ${problems[id]}',
                        photo.path,
                        photo.digest == null ? 'Review' : 'Locate',
                        () => _fix(photo),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!recovery) ...[
                          _row(
                            LucideIcons.databaseBackup,
                            'Back up catalog',
                            'Includes edits, history, albums and queue. Back up your original photos separately.',
                            'Back up now',
                            () => _save(),
                            primary: true,
                          ),
                          TextButton.icon(
                            icon: const Icon(LucideIcons.folderOpen, size: 16),
                            label: const Text('Back up to another drive…'),
                            onPressed: running
                                ? null
                                : () => _run(() => _save(external: true)),
                          ),
                          const Divider(),
                        ],
                        if (recent.isNotEmpty)
                          _row(
                            LucideIcons.history,
                            'Latest local backup',
                            _stamp(recent.first),
                            'Restore',
                            () => _restore(from: recent.first),
                          ),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton.icon(
                              icon: const Icon(
                                LucideIcons.folderOpen,
                                size: 16,
                              ),
                              label: const Text('Choose backup folder…'),
                              onPressed: running
                                  ? null
                                  : () => _run(() => _restore()),
                            ),
                            if (!recovery && vault.previous != null)
                              TextButton(
                                onPressed: running
                                    ? null
                                    : () =>
                                          _run(() => _restore(previous: true)),
                                child: const Text('Return to previous catalog'),
                              ),
                          ],
                        ),
                        if (!recovery) ...[
                          const Divider(),
                          _row(
                            LucideIcons.scanSearch,
                            'Verify originals',
                            'Check every file against its saved identity. Review missing, replaced or older sources below.',
                            'Check files',
                            _check,
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              if (status.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  color: base,
                  child: SelectableText(
                    status,
                    style: small.copyWith(
                      color: failed ? Colors.orangeAccent : gold,
                    ),
                    maxLines: 3,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (scanning)
            TextButton(
              onPressed: () => setState(() => stop = true),
              child: const Text('Stop check'),
            ),
          TextButton(
            onPressed: running ? null : widget.close,
            child: Text(recovery ? 'Exit' : 'Done'),
          ),
        ],
      ),
    );
  }
}
