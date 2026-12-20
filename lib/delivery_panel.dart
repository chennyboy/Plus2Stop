import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'chrome.dart';
import 'delivery.dart';

Future<void> deliveries(BuildContext context, ExportQueue queue) => showDialog(
  context: context,
  builder: (ctx) => ListenableBuilder(
    listenable: queue,
    builder: (context, _) {
      final entries = queue.entries;
      final items = [
        for (final item in entries)
          if (item.stage == Stage.rendering) item,
        for (final item in entries)
          if (item.stage == Stage.failed) item,
        for (final item in entries)
          if (item.stage == Stage.waiting) item,
        for (final item in entries.reversed)
          if (!item.pending && item.stage != Stage.failed) item,
      ];
      return AlertDialog(
        title: Row(
          children: [
            const Expanded(child: Text('Export queue')),
            if (queue.paused) ...[
              Text(
                queue.rendering ? 'Pausing after current' : 'Paused',
                style: text.copyWith(color: gold),
              ),
              const SizedBox(width: 18),
            ],
            Text(
              '${queue.pending} left   ·   ${queue.failed} failed',
              style: small,
            ),
          ],
        ),
        content: SizedBox(
          width: 580,
          height: 350,
          child: items.isEmpty
              ? const Center(
                  child: Text('Queued exports will appear here.', style: small),
                )
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final job = items[i];
                    final spec = job.spec;
                    final failed = job.stage == Stage.failed;
                    final complete = job.stage == Stage.finished;
                    final summary =
                        '${spec.extension.toUpperCase()} · ${spec.profile == 'p3' ? 'Display P3' : 'sRGB'} · ${spec.size == 0 ? 'Full size' : '${spec.size} px'}   ·   ${job.stage.name}';
                    return Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: const BoxDecoration(
                        border: Border(bottom: line),
                      ),
                      child: Row(
                        children: [
                          if (job.stage == Stage.rendering)
                            const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else
                            Icon(
                              failed
                                  ? LucideIcons.triangleAlert
                                  : complete
                                  ? LucideIcons.check
                                  : LucideIcons.clock,
                              color: failed
                                  ? Colors.orangeAccent
                                  : complete
                                  ? gold
                                  : dust,
                              size: 18,
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.basename(job.path),
                                  style: text,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  summary,
                                  style: small.copyWith(
                                    color: complete ? gold : dust,
                                  ),
                                ),
                                Tooltip(
                                  message: job.note.isEmpty
                                      ? spec.folder
                                      : job.note,
                                  child: Text(
                                    job.note.isEmpty ? spec.folder : job.note,
                                    style: small,
                                    maxLines: failed ? 3 : 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (complete)
                            action(
                              LucideIcons.folderOpen,
                              'Open folder',
                              () => Process.start('explorer.exe', [
                                p.normalize(spec.folder),
                              ]),
                            ),
                          if (job.digest != null &&
                              (failed || job.stage == Stage.cancelled))
                            action(
                              LucideIcons.refreshCw,
                              'Retry export',
                              () => queue.retry(job),
                            ),
                          if (job.stage == Stage.waiting)
                            action(
                              LucideIcons.x,
                              'Cancel export',
                              () => queue.cancel(job),
                            )
                          else if (!job.pending)
                            action(
                              LucideIcons.x,
                              'Dismiss',
                              () => queue.dismiss(job),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: queue.clear,
            child: const Text('Clear completed'),
          ),
          OutlinedButton(
            onPressed: queue.paused || queue.pending > 0
                ? () => queue.pause(!queue.paused)
                : null,
            child: Text(queue.paused ? 'Resume' : 'Pause after current'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      );
    },
  ),
);
