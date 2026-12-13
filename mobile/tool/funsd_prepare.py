"""Builds the FUNSD form-reading bench (lib/lab/funsd_bench.dart) from the FUNSD dataset.

FUNSD (Jaume et al., 2019) is for research use only, so its files are not in this repo. To rebuild the bench:
  1. Download https://guillaumejaume.github.io/FUNSD/dataset.zip and unzip it into a folder of its own.
  2. python -I tool/funsd_prepare.py <that folder>/dataset/testing_data <out folder>
  3. adb push <out folder> /data/local/tmp/funsd
     adb shell "run-as app.filee.offline sh -c 'mkdir -p files/funsd && cp /data/local/tmp/funsd/* files/funsd/'"
  4. flutter build apk --debug --dart-define=FILEE_BENCH=funsd, install, open the app.

Takes the 20 test forms with the most label -> answer links (4 to 20). For each: the label text and the box of its
answer (the truth), and every written answer's box, which the bench paints white to make the form blank.
"""
import glob
import json
import os
import shutil
import sys

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
rows = []
for f in sorted(glob.glob(os.path.join(src, 'annotations', '*.json'))):
    form = json.load(open(f, encoding='utf8'))['form']
    ents = {e['id']: e for e in form}
    fields = []
    for e in form:
        if e['label'] != 'question' or not e['text'].strip():
            continue
        answers = [ents[b] for a, b in e['linking'] if a == e['id'] and b in ents and ents[b]['label'] == 'answer']
        boxes = [a['box'] for a in answers if a['text'].strip()]
        if not boxes:
            continue
        box = [min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes)]
        fields.append({'label': e['text'].strip(), 'box': box})
    white = [e['box'] for e in form if e['label'] == 'answer' and e['text'].strip()]
    rows.append((len(fields), os.path.basename(f)[:-5], fields, white))
rows.sort(key=lambda r: -r[0])
for n, name, fields, white in [r for r in rows if 4 <= r[0] <= 20][:20]:
    json.dump({'id': name, 'fields': fields, 'white': white}, open(os.path.join(out, name + '.json'), 'w', encoding='utf8'))
    shutil.copy(os.path.join(src, 'images', name + '.png'), out)
print('done')
