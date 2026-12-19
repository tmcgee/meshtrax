#!/usr/bin/env python3
"""Writes lib/src/mecp_codebooks.dart from the MECP language packs.

Usage: python3 tool/gen_codebooks.py <MECP checkout>/languages v1.5.0

English stays in lib/src/mecp_codebook_en.dart. Every other pack listed in LANGUAGES
becomes one const Codebook. Only the layout changes, JSON to Dart; the packs
are (c) the MECP contributors, CC BY 4.0 (see LICENSE-LANGUAGES).
"""
import json
import sys
from pathlib import Path

# The MeshTrax languages MECP has a pack for. bg, hu, ko and sl have none
# and read in English.
LANGUAGES = ['de', 'es', 'fr', 'it', 'ja', 'nl', 'pl', 'pt', 'ru', 'sk',
             'sv', 'uk', 'zh-cn']


def lit(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$') + "'"


def main():
    src, version = Path(sys.argv[1]), sys.argv[2]
    en = json.loads((src / 'en.json').read_text(encoding='utf-8'))
    out = [
        f'// GENERATED from MECP {version} languages/*.json by',
        '// tool/gen_codebooks.py. Do not edit by hand.',
        '//',
        '// The MECP language packs, (c) the MECP contributors,',
        '// https://github.com/mecp-org/MECP, licensed CC BY 4.0',
        '// (see LICENSE-LANGUAGES). Only the layout has changed: JSON to Dart.',
        '',
        "import 'mecp_codebook_en.dart' as en;",
        '',
        '/// One MECP language pack: what the codes and severities read as.',
        'final class Codebook {',
        '  /// The pack code: `en`, `de`, `zh-cn`.',
        '  final String language;',
        '',
        '  /// Severity words, by severity digit.',
        '  final Map<int, String> severityWords;',
        '',
        '  /// Category names, by category letter.',
        '  final Map<String, String> categoryNames;',
        '',
        '  /// Code meanings, by code.',
        '  final Map<String, String> codeMeanings;',
        '',
        "  /// Shown for a code the codebook doesn't have.",
        '  final String unknownCode;',
        '',
        '  const Codebook({',
        '    required this.language,',
        '    required this.severityWords,',
        '    required this.categoryNames,',
        '    required this.codeMeanings,',
        '    required this.unknownCode,',
        '  });',
        '',
        '  /// English, from mecp_codebook_en.dart.',
        '  static const english = Codebook(',
        "    language: 'en',",
        '    severityWords: en.severityWords,',
        '    categoryNames: en.categoryNames,',
        '    codeMeanings: en.codeMeanings,',
        '    unknownCode: en.unknownCode,',
        '  );',
        '',
        '  /// Every pack, by pack code.',
        '  static const all = <String, Codebook>{',
        "    'en': english,",
    ]
    for lang in LANGUAGES:
        out.append(f"    {lit(lang)}: _{lang.replace('-c', 'C')},")
    out += [
        '  };',
        '',
        '  /// The pack for a language tag such as `de`, `de-AT`, `zh_Hans` or',
        '  /// `zh`: the exact tag first, then its first part (MECP\'s rule for',
        '  /// the language hint). All Chinese reads as `zh-cn`,',
        '  /// the pack MeshTrax\'s Chinese matches. English when there is no pack.',
        '  static Codebook forLanguage(String tag) {',
        "    final t = tag.toLowerCase().replaceAll('_', '-');",
        "    if (t == 'zh' || t.startsWith('zh-')) return all['zh-cn']!;",
        "    return all[t] ?? all[t.split('-').first] ?? english;",
        '  }',
        '}',
    ]
    for lang in LANGUAGES:
        d = json.loads((src / f'{lang}.json').read_text(encoding='utf-8'))
        missing = set(en['codes']) - set(d['codes'])
        if missing or set(d['severities']) != set(en['severities']) \
                or set(d['categories']) != set(en['categories']):
            sys.exit(f'{lang}.json is incomplete: {sorted(missing)}')
        out += ['', f"// {d['language_name_en']} ({lang}.json).",
                f"const _{lang.replace('-c', 'C')} = Codebook(",
                f'  language: {lit(lang)},', '  severityWords: {']
        for k in en['severities']:
            out.append(f"    {k}: {lit(d['severities'][k]['local'])},")
        out += ['  },', '  categoryNames: {']
        for k in en['categories']:
            out.append(f"    {lit(k)}: {lit(d['categories'][k]['name'])},")
        out += ['  },', '  codeMeanings: {']
        for k in en['codes']:
            out.append(f"    {lit(k)}: {lit(d['codes'][k])},")
        out += ['  },', f"  unknownCode: {lit(d['ui']['unknown_code'])},", ');']
    Path(__file__).resolve().parent.parent.joinpath('lib/src/mecp_codebooks.dart') \
        .write_text('\n'.join(out) + '\n', encoding='utf-8')


main()
