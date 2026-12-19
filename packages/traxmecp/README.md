# traxmecp

Reads and writes MECP (Mesh Emergency Communication Protocol) v1.5.0
messages, such as `MECP/0/M01 P04 39.1234,-104.5678 2pax`.

- `lib/src/mecp.dart`: the decoder, encoder and validator. A port of MECP's
  reference `scripts/check-freetext.mjs`, from Blake Latchford's
  [MECP-polyglot](https://github.com/Blake-Latchford/MECP-polyglot) (MIT,
  see LICENSE).
- `lib/src/mecp_codebook_en.dart`: the English codebook, from MECP's
  `languages/en.json` (CC BY 4.0, see LICENSE-LANGUAGES).
- `lib/src/mecp_codebooks.dart`: `Codebook`, English and 13 more of MECP's language
  packs (CC BY 4.0, see LICENSE-LANGUAGES). Generated; to refresh it from
  an MECP checkout: `python3 tool/gen_codebooks.py <MECP>/languages v1.5.0`.
- `test/mecp-v1.5.0/`: the v1.5.0 conformance vectors (CC0, see
  test/mecp-v1.5.0/LICENSE-PROTOCOL).

Spec: https://github.com/mecp-org/MECP/blob/main/SPEC.md
