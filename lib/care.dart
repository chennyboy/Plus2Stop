import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'backup.dart';
import 'dialogs.dart' show StudioDialog;
import 'theme.dart';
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

enum _Section { originals, backup, restore }

class _CatalogCareState extends State<CatalogCare> {
  _Section section = _Section.originals;
  double? progress;
  bool running = false, stop = false, scanning = false, failed = false;
  String status = '';
  final problems = <int, String>{};
  Vault get vault => widget.vault;
  bool get recovery => widget.catalog == null;
  Future<void> _run(Future<void> Function() job) async {
    if (running) return;
    setState(() {
      progress = null;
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
          title: DialogHeading(LucideIcons.triangleAlert, title),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(child: Text(description, style: text)),
          ),
          actions: [
            TextButton(
              autofocus: true,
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
        setState(() {
          progress = checked / items.length;
          status = 'Checking originals  ·  $checked / ${items.length}';
        });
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
    Widget? extra,
    bool warning = false,
  }) {
    final run = running ? null : () => _run(job);
    final control = primary
        ? FilledButton(onPressed: run, child: Text(button))
        : OutlinedButton(onPressed: run, child: Text(button));
    final stacked = MediaQuery.textScalerOf(context).scale(15) > 19;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 21, color: warning ? accent : dust),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: text.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 5),
                Tooltip(
                  message: detail,
                  child: Text(
                    detail,
                    style: small.copyWith(height: 1.45),
                    maxLines: warning ? 3 : null,
                    overflow: warning ? TextOverflow.ellipsis : null,
                  ),
                ),
                ?extra,
                if (stacked) ...[const SizedBox(height: 12), control],
              ],
            ),
          ),
          if (!stacked) ...[const SizedBox(width: 16), control],
        ],
      ),
    );
  }

  Widget _link(String label, Future<void> Function() job) => TextButton(
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 42),
      foregroundColor: ink,
      padding: EdgeInsets.zero,
    ),
    onPressed: running ? null : () => _run(job),
    child: Text(label),
  );

  Widget _sections() => SegmentedButton<_Section>(
    segments: const [
      ButtonSegment(value: _Section.originals, label: Text('Originals')),
      ButtonSegment(value: _Section.backup, label: Text('Backup')),
      ButtonSegment(value: _Section.restore, label: Text('Restore')),
    ],
    selected: {section},
    showSelectedIcon: false,
    expandedInsets: EdgeInsets.zero,
    style: SegmentedButton.styleFrom(
      selectedBackgroundColor: const Color(0xff454549),
      selectedForegroundColor: ink,
      foregroundColor: dust,
      backgroundColor: base,
      textStyle: text.copyWith(fontWeight: FontWeight.w500),
      minimumSize: const Size(0, 42),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      side: line,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    onSelectionChanged: running
        ? null
        : (values) => setState(() {
            section = values.single;
            status = '';
            failed = false;
          }),
  );

  @override
  Widget build(BuildContext context) {
    final latest = vault.recent.firstOrNull;
    final count = widget.catalog?.photos.length ?? 0;
    final ids = problems.keys.toList();
    final current = recovery ? _Section.restore : section;
    final main = switch (current) {
      _Section.originals => _row(
        LucideIcons.scanSearch,
        'Verify originals',
        'Check for missing or changed files. Plus2Stop verifies a file before reconnecting it. Edits and ratings stay with the photo.',
        'Check files',
        _check,
      ),
      _Section.backup => _row(
        LucideIcons.databaseBackup,
        'Back up catalog',
        'Includes edits, history, albums and the export queue. Back up originals and sidecars separately.',
        'Back up now',
        () => _save(),
        primary: true,
        extra: _link('Back up to another drive…', () => _save(external: true)),
      ),
      _Section.restore => _row(
        LucideIcons.history,
        'Restore catalog',
        latest == null
            ? 'Choose a folder with a Plus2Stop backup.'
            : 'Latest local backup  ·  ${_stamp(latest)}',
        latest == null ? 'Choose folder…' : 'Restore',
        () => _restore(from: latest),
        primary: recovery,
        extra: Wrap(
          spacing: 16,
          children: [
            if (latest != null)
              _link('Choose backup folder…', () => _restore()),
            if (!recovery && vault.previous != null)
              _link(
                'Return to previous catalog',
                () => _restore(previous: true),
              ),
          ],
        ),
      ),
    };
    return PopScope(
      canPop: !running,
      child: StudioDialog(
        title: recovery ? 'Recover a catalog' : 'Catalog care',
        icon: LucideIcons.database,
        width: 654,
        onClose: widget.close,
        canClose: !running,
        scrollBody: false,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!recovery) ...[_sections(), const SizedBox(height: 12)],
            if (running) LinearProgressIndicator(value: progress, minHeight: 3),
            Flexible(
              child: ListView.builder(
                key: ValueKey(current),
                shrinkWrap: true,
                itemCount: 1 + (current == _Section.originals ? ids.length : 0),
                itemBuilder: (context, i) {
                  if (i != 0) {
                    final id = ids[i - 1];
                    final photo = widget.catalog!.byId(id)!;
                    return Column(
                      children: [
                        const Divider(height: 1),
                        _row(
                          LucideIcons.triangleAlert,
                          photo.name,
                          '${problems[id]}\n${photo.path}',
                          photo.digest == null ? 'Review' : 'Locate original',
                          () => _fix(photo),
                          warning: true,
                        ),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (recovery)
                        const Text(
                          'Choose a trusted backup to open a separate copy of your catalog. Your existing files stay in place.',
                          style: text,
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Text(
                                '$count ${count == 1 ? 'photo' : 'photos'}',
                                style: text,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Tooltip(
                                  message: vault.active,
                                  child: Text(
                                    vault.active,
                                    style: small,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 1),
                      main,
                      if (status.isNotEmpty)
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: base,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: SelectableText(
                              status,
                              style: small.copyWith(
                                color: failed
                                    ? Theme.of(context).colorScheme.error
                                    : ink,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        actions: [
          if (scanning)
            OutlinedButton(
              onPressed: stop ? null : () => setState(() => stop = true),
              child: Text(stop ? 'Stopping…' : 'Stop check'),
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
