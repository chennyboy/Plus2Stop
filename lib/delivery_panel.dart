import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'theme.dart';
import 'delivery.dart';
import 'dialogs.dart' show ExportThumbnail, StudioDialog;
import 'library/catalog.dart';

/// Reveal a completed file on macOS. If it has since moved, open its folder.
Future<void> openOutputFolder(
  BuildContext context,
  String folder, {
  String? file,
}) async {
  final path = p.normalize(folder);
  try {
    if (!await Directory(path).exists()) {
      throw FileSystemException('Folder unavailable', path);
    }
    if (Platform.isMacOS) {
      final result = await Process.run(
        '/usr/bin/open',
        file != null && await File(file).exists() ? ['-R', file] : [path],
      );
      if (result.exitCode != 0) {
        throw ProcessException(
          '/usr/bin/open',
          [path],
          result.stderr.toString(),
          result.exitCode,
        );
      }
    } else {
      await Process.start(
        Platform.isWindows ? 'explorer.exe' : 'xdg-open',
        [path],
        mode: ProcessStartMode.detached,
      );
    }
  } on IOException {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not open $path. Check that the folder is available.',
          ),
        ),
      );
    }
  }
}

Future<void> deliveries(
  BuildContext context,
  ExportQueue queue, {
  Catalog? catalog,
}) => showDialog<void>(
  context: context,
  builder: (ctx) => ListenableBuilder(
    listenable: queue,
    builder: (context, _) {
      final entries = queue.entries;
      final items = [
        for (final stage in [Stage.rendering, Stage.failed, Stage.waiting])
          for (final item in entries)
            if (item.stage == stage) item,
        for (final item in entries.reversed)
          if (!item.pending && item.stage != Stage.failed) item,
      ];
      final canClear = entries.any(
        (e) => !e.pending && e.stage != Stage.failed,
      );
      final finished = entries.where((e) => e.stage == Stage.finished).length;
      final paused = queue.paused
          ? queue.rendering
                ? '   /   Pausing after current'
                : '   /   Paused'
          : '';
      final summary =
          '${items.length} ${items.length == 1 ? 'photo' : 'photos'}   /   $finished finished   /   ${queue.failed} failed$paused';
      return StudioDialog(
        title: 'Export queue',
        width: items.isEmpty ? 560 : 920,
        scrollBody: items.isEmpty,
        body: items.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 25),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.upload, size: 30, color: dust),
                    const SizedBox(height: 18),
                    Text(
                      'No exports yet',
                      style: text.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Select photos and choose Export (${shortcut('Ctrl+Shift+E')}).',
                      style: small,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            : SizedBox(
                height: 440,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              summary,
                              style: text.copyWith(color: dust),
                            ),
                          ),
                        ),
                        if (queue.paused || queue.pending > 0) ...[
                          gap,
                          Expanded(
                            flex: 2,
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: OutlinedButton.icon(
                                onPressed: () => queue.pause(!queue.paused),
                                icon: Icon(
                                  queue.paused
                                      ? LucideIcons.play
                                      : LucideIcons.pause,
                                  size: 18,
                                ),
                                label: Text(
                                  queue.paused
                                      ? 'Resume'
                                      : 'Pause after current',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) => _QueueRow(
                          queue,
                          items[i],
                          catalog?.byPath(items[i].path),
                          key: ValueKey(items[i].id),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        actions: [
          if (canClear)
            TextButton(
              onPressed: queue.clear,
              child: const Text('Clear completed'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ink,
              foregroundColor: base,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      );
    },
  ),
);

class _QueueRow extends StatelessWidget {
  final ExportQueue queue;
  final Delivery job;
  final Photo? photo;
  const _QueueRow(this.queue, this.job, this.photo, {super.key});

  @override
  Widget build(BuildContext context) {
    final spec = job.spec;
    final failed = job.stage == Stage.failed;
    final complete = job.stage == Stage.finished;
    final (icon, stage) = switch (job.stage) {
      Stage.failed => (LucideIcons.triangleAlert, 'Failed'),
      Stage.finished => (LucideIcons.circleCheck, 'Finished'),
      Stage.waiting => (LucideIcons.clock, 'Waiting'),
      Stage.skipped => (LucideIcons.chevronsRight, 'Skipped'),
      Stage.cancelled => (LucideIcons.ban, 'Cancelled'),
      Stage.rendering => (LucideIcons.loader, 'Exporting'),
    };
    final output = complete && p.isAbsolute(job.note) ? job.note : null;
    final format = switch (spec.extension) {
      'jpg' => 'JPEG',
      'tif' || 'tiff' => '16-bit TIFF',
      _ => spec.extension.toUpperCase(),
    };
    final name = output == null
        ? '${spec.stem(job.path, job.sequence)}.${spec.extension}'
        : p.basename(output);
    final detail = job.note.isEmpty ? spec.folder : job.note;
    final settings =
        '$format · ${spec.profile == 'p3' ? 'Display P3' : 'sRGB'} · ${spec.size == 0 ? 'Full size' : '${spec.size} px'}';
    final description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: job.path,
          child: Text(
            name,
            style: text.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 4),
        Tooltip(
          message: '$settings\n$detail',
          child: Text(
            detail,
            style: small,
            maxLines: failed ? null : 2,
            overflow: failed ? null : TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (job.stage == Stage.rendering)
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          Icon(icon, size: 20, color: failed ? accent : dust),
        gap,
        Text(stage, style: text.copyWith(fontWeight: FontWeight.w500)),
      ],
    );
    final actions = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        if (complete)
          OutlinedButton(
            onPressed: () =>
                openOutputFolder(context, spec.folder, file: output),
            child: Text(Platform.isMacOS ? 'Reveal in Finder' : 'Open folder'),
          ),
        if (job.digest != null && (failed || job.stage == Stage.cancelled))
          OutlinedButton(
            onPressed: () => queue.retry(job),
            child: const Text('Retry export'),
          ),
        if (job.stage == Stage.waiting)
          TextButton(
            onPressed: () => queue.cancel(job),
            child: const Text('Cancel export'),
          )
        else if (!job.pending)
          IconButton(
            tooltip: 'Dismiss',
            onPressed: () => queue.dismiss(job),
            icon: const Icon(LucideIcons.x, size: 18),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          final stacked =
              box.maxWidth < 750 ||
              MediaQuery.textScalerOf(context).scale(15) > 17;
          return Row(
            children: [
              SizedBox(
                width: 87,
                height: 58,
                child: ExportThumbnail(photo, fit: BoxFit.cover),
              ),
              const SizedBox(width: 20),
              if (stacked)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      description,
                      const SizedBox(height: 8),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 16,
                        children: [status, actions],
                      ),
                    ],
                  ),
                )
              else ...[
                Expanded(child: description),
                const SizedBox(width: 18),
                SizedBox(width: 145, child: status),
                SizedBox(
                  width: 220,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: actions,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
