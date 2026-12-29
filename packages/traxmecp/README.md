# traxmecp

The language packs of MECP (Mesh Emergency Communication Protocol) v1.6.1:
what its codes, severities and categories read as. Reading and checking MECP
messages is the [mecp](https://pub.dev/packages/mecp) package's job.

- `lib/src/mecp_codebook_en.dart`: the English codebook, from MECP's
  `languages/en.json` (CC BY 4.0, see LICENSE-LANGUAGES).
- `lib/src/mecp_codebooks.dart`: `Codebook`, English and 13 more of MECP's language
  packs (CC BY 4.0, see LICENSE-LANGUAGES). Generated; to refresh it from
  an MECP checkout: `python3 tool/gen_codebooks.py <MECP>/languages v1.6.1`.
