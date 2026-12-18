import json, sys
import os
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
sys.path.insert(0, HERE)
from translations import T, LANGS
strings = {}
for key, vals in sorted(T.items()):
    strings[key] = {"extractionState": "manual", "localizations": {
        lang: {"stringUnit": {"state": "translated", "value": v}} for lang, v in zip(LANGS, vals)}}
out = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
json.dump(out, open(os.path.join(ROOT, 'Shared', 'Localizable.xcstrings'), 'w'), ensure_ascii=False, indent=2)
# preview table: {key: {ar:..,es:..}}
json.dump({k: dict(zip(LANGS, v)) for k, v in T.items()}, open(os.path.join(HERE, 'i18n.json'), 'w'), ensure_ascii=False, separators=(',', ':'))
print(len(strings), "strings x", len(LANGS), "languages")
