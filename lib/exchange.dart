import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'chrome.dart';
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
  Widget row(String name, Recipe data) {
    final recipe = data['recipe'] as Recipe;
    final tags = (data['tags'] as List).join(', ');
    final flag = switch (data['flag']) {
      1 => 'Pick',
      -1 => 'Rejected',
      _ => 'Unflagged',
    };
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(name, style: text.copyWith(color: gold)),
              ),
              Text('${data['rating']} ★   ·   $flag', style: small),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            recipe.isEmpty
                ? 'No adjustments'
                : recipe.keys
                      .map(
                        (key) =>
                            recipe[key] is num ? '$key ${recipe[key]}' : key,
                      )
                      .join('   ·   '),
            style: text,
          ),
          if (tags.isNotEmpty) Text(tags, style: small),
        ],
      ),
    );
  }

  return showDialog<Exchange>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        conflict
            ? 'Resolve different edits'
            : same
            ? 'Edits match'
            : 'Portable edits',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(p.basename(sidecar.file.path), style: text),
              const SizedBox(height: 6),
              Text(
                sidecar.error ??
                    (conflict
                        ? 'Use disk settings in the catalog, or save the catalog over the sidecar. Replacing it keeps one .bak copy.'
                        : 'Move this JSON file with the original. Your photo stays untouched. History and versions stay in this catalog.'),
                style: small.copyWith(
                  color: sidecar.error == null ? dust : Colors.orangeAccent,
                ),
              ),
              row('Catalog', local),
              if (conflict) row('Sidecar', sidecar.data!),
              if (sidecar.backup != null)
                row('Previous backup', sidecar.backup!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(same ? 'Close' : 'Cancel'),
        ),
        if (sidecar.backup != null)
          TextButton(
            onPressed: () => Navigator.pop(ctx, Exchange.recover),
            child: const Text('Use backup'),
          ),
        if (conflict)
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, Exchange.read),
            child: const Text('Use sidecar'),
          ),
        if (!same && sidecar.error == null)
          FilledButton(
            onPressed: () => Navigator.pop(ctx, Exchange.write),
            child: Text(conflict ? 'Replace sidecar' : 'Save sidecar'),
          ),
      ],
    ),
  );
}
