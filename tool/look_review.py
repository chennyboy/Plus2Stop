"""Summarize proof distances, not a perceptual similarity guarantee. No third party packages."""
import collections
import csv
from pathlib import Path
from statistics import mean

pairs = collections.defaultdict(list)
with open('docs/qa/060-art.csv', 'w', newline='', encoding='utf-8') as report:
    output = csv.writer(report)
    output.writerow('scene looks monochromes maxBlackPct blackLook maxWhitePct whiteLook leastDelta nearest platinumAlabaster cleanMarket goldenBlackPct noirWhitePct'.split())
    for d in sorted(Path('local/proofs').iterdir()):
        with (d / 'stats.csv').open(encoding='utf-8') as file:
            stats = {r['id']: r for r in csv.DictReader(file)}
        with (d / 'distance.csv').open(encoding='utf-8') as file:
            distance = {(r['a'], r['b']): float(r['delta']) for r in csv.DictReader(file)}
        if len(stats) != 100 or len(distance) != 4950:
            raise ValueError(f'Incomplete proof run: {d}')
        if not d.name.endswith('.png'):
            for k, v in distance.items():
                pairs[k].append(v)
        def pct(look, field):
            return round(float(stats[look][field]), 2)
        dark = max(stats, key=lambda i: pct(i, 'blackPct'))
        bright = max(stats, key=lambda i: pct(i, 'whitePct'))
        nearest = min(distance, key=distance.get)
        output.writerow([d.name, len(stats), sum(r['group'] == 'Black & White' for r in stats.values()),
                         pct(dark, 'blackPct'), dark, pct(bright, 'whitePct'), bright,
                         round(distance[nearest], 2), '+'.join(nearest), round(distance['platinum', 'alabaster'], 2),
                         round(distance['clean', 'market'], 2), pct('golden-hour', 'blackPct'), pct('hard-noir', 'whitePct')])
if len(pairs) != 4950:
    raise ValueError('No JPEG/RAW results')
for pair in sorted(pairs, key=lambda p: mean(pairs[p]))[:5] + [('platinum', 'alabaster'), ('clean', 'market')]:
    print('+'.join(pair), round(mean(pairs[pair]), 2))
