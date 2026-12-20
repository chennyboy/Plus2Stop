import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'dialogs.dart' show StudioDialog;
import 'theme.dart';
import 'edits.dart';
import 'library/catalog.dart';
import 'sidecar.dart';

enum Exchange { write, read, recover }

Future<Exchange?> reviewSidecar(
  BuildContext context,
  Photo photo,
  Sidecar sidecar,
) {
  final local = Sidecar.capture(photo);
  final same = jsonEncode(local) == jsonEncode(sidecar.data);
  final conflict = sidecar.data != null && !same;
  Widget row(IconData icon, String name, Recipe data) {
    final recipe = data['recipe'] as Recipe;
    final tags = (data['tags'] as List).join(', ');
    final flag = switch (data['flag']) {
      1 => 'Pick',
      -1 => 'Rejected',
      _ => 'Unflagged',
    };
    String label(String key) => key.isEmpty
        ? 'Unnamed adjustment'
        : '${key[0].toUpperCase()}${key.substring(1)}';
    final changes = [
      for (final entry in recipe.entries)
        if (entry.value is num)
          '${label(entry.key)} ${entry.value}'
        else if (entry.key == 'look' && entry.value is Map)
          '${entry.value['name']} ${entry.value['amount']}%'
        else
          label(entry.key),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: dust),
                  gap,
                  Flexible(
                    child: Text(
                      name,
                      style: text.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${data['rating']}',
                    semanticsLabel: '${data['rating']} stars',
                    style: text,
                  ),
                  const SizedBox(width: 4),
                  const Icon(LucideIcons.star, size: 14, color: dust),
                  const SizedBox(width: 12),
                  Text(flag, style: small),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            changes.isEmpty ? 'No adjustments' : changes.join('   ·   '),
            style: small,
          ),
          if (tags.isNotEmpty) Text('Tags  ·  $tags', style: small),
        ],
      ),
    );
  }

  return showDialog<Exchange>(
    context: context,
    builder: (ctx) => StudioDialog(
      title: conflict
          ? 'Resolve different edits'
          : same
          ? 'Edits match'
          : 'Portable edits',
      icon: LucideIcons.fileText,
      width: 654,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tooltip(
            message: sidecar.file.path,
            child: Text(
              p.basename(sidecar.file.path),
              style: text.copyWith(color: dust),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 10),
          row(LucideIcons.database, 'Catalog', local),
          if (conflict) ...[
            const Divider(height: 1),
            row(LucideIcons.fileText, 'Sidecar', sidecar.data!),
          ],
          if (sidecar.backup != null) ...[
            const Divider(height: 1),
            row(LucideIcons.history, 'Previous backup', sidecar.backup!),
          ],
          const Divider(height: 24),
          Text(
            sidecar.error ??
                (conflict
                    ? '“Use sidecar” loads its edits into the catalog. “Replace sidecar” writes the catalog edits to disk and keeps one backup.'
                    : 'Keep this JSON file with the original photo. History and versions stay in the catalog.'),
            style: text.copyWith(
              height: 1.45,
              color: sidecar.error == null
                  ? dust
                  : Theme.of(ctx).colorScheme.error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx),
          child: Text(same ? 'Close' : 'Cancel'),
        ),
        if (sidecar.backup != null)
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, Exchange.recover),
            child: const Text('Use backup'),
          ),
        if (conflict) ...[
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, Exchange.write),
            child: const Text('Replace sidecar'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, Exchange.read),
            child: const Text('Use sidecar'),
          ),
        ] else if (!same && sidecar.error == null)
          FilledButton(
            onPressed: () => Navigator.pop(ctx, Exchange.write),
            child: const Text('Save sidecar'),
          ),
      ],
    ),
  );
}
