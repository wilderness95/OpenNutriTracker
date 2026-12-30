import 'package:opennutritracker/features/hu_food/domain/fold_accents.dart';

/// The text search over the lists kept on the phone, shared by the products
/// and the basic foods.

final _separators = RegExp('[^a-z0-9]+');

/// [text] as the words the search compares: lower case, without accents.
List<String> searchWords(String text) => [
  for (final word in foldAccents(text).split(_separators))
    if (word.isNotEmpty) word,
];

/// What a scan reads: `| tejfol 20 | mizo |`, the name before the rest.
String searchText(String name, String rest) =>
    '| ${searchWords(name).join(' ')} | ${searchWords(rest).join(' ')} |';

/// How well [text] answers [words], or null when it lacks one of them.
///
/// Whole words count before endings, those before beginnings, and those before
/// fragments: Hungarian puts what a thing is at the end of the word, so on
/// "hagyma" a "fokhagyma" fits better than "hagymás burgonya". A match in the
/// name counts before one in the rest, which is worth [restWorth] as much.
/// `inside` says that a word was found as a mere fragment.
({double score, bool inside})? searchScore(
  String text,
  List<String> words, {
  required double restWorth,
}) {
  final nameEnd = text.indexOf('|', 1);
  var score = 0.0;
  var inside = false;
  for (final word in words) {
    var at = text.indexOf(' $word ');
    double worth = 6;
    if (at < 0 && word.length >= compoundLength) {
      at = text.indexOf('$word ');
      worth = 5;
    }
    if (at < 0) {
      at = text.indexOf(' $word');
      worth = 4;
    }
    if (at < 0) {
      // One or two letters inside a word say nothing.
      if (word.length < 3) return null;
      at = text.indexOf(word);
      worth = 2;
      inside = true;
    }
    if (at < 0) return null;
    score += at < nameEnd ? worth : worth * restWorth;
  }
  score /= words.length;
  if (text.startsWith('| ${words.first}')) score += 1;
  return (score: score, inside: inside);
}

/// How well a food called [title] answers [query], for the ranking of the
/// combined results: 1 when that is its name, 0.9 (what the ranking gives at
/// most for less) when its name ends that way, so "Marhapörkölt" or "Trappista
/// sajt" for "pörkölt" or "sajt". What stands in brackets does not count.
double hungarianTitleScore(String title, String query) {
  final name = searchWords(title.split(' (').first).join();
  final asked = searchWords(query).join();
  if (name == asked) return 1;
  return asked.length >= compoundLength && name.endsWith(asked) ? 0.9 : 0;
}

/// From how many letters on the end of a word says what it is: "sajt" in
/// "krémsajt", but not "só" in "borsó".
const compoundLength = 4;
