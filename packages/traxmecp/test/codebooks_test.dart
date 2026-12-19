import 'package:traxmecp/codebooks.dart';
import 'package:test/test.dart';

void main() {
  final english = Codebook.english;

  test('every pack has every code, severity and category English has', () {
    for (final book in Codebook.all.values) {
      expect(book.codeMeanings.keys, english.codeMeanings.keys, reason: book.language);
      expect(book.severityWords.keys, english.severityWords.keys, reason: book.language);
      expect(book.categoryNames.keys, english.categoryNames.keys, reason: book.language);
      expect(book.codeMeanings.values.every((m) => m.trim().isNotEmpty), isTrue,
          reason: book.language);
    }
  });

  test('a language tag finds its pack, or English', () {
    expect(Codebook.forLanguage('de').language, 'de');
    expect(Codebook.forLanguage('de-AT').language, 'de');
    expect(Codebook.forLanguage('pt_BR').language, 'pt');
    expect(Codebook.forLanguage('zh').language, 'zh-cn');
    expect(Codebook.forLanguage('zh-Hans-CN').language, 'zh-cn');
    for (final none in ['en', 'bg', 'hu', 'ko', 'sl']) {
      expect(Codebook.forLanguage(none), same(english), reason: none);
    }
  });

  test('German reads in German', () {
    final de = Codebook.forLanguage('de');
    expect(de.codeMeanings['L02'], isNot(english.codeMeanings['L02']));
    expect(de.unknownCode, 'Unbekannter Code');
  });
}
