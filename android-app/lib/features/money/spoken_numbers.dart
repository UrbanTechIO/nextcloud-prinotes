/// Works out amounts said in words ("three hundred and five"), so the app does not have to trust the AI's
/// reading of them. English only. When a phrase could mean more than one thing ("twelve fifty" is 12.50 or
/// 1250), nothing is returned for the whole sentence rather than a guess.
const _units = {
  'zero': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9,
};
const _teens = {
  'ten': 10, 'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16,
  'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
};
const _tens = {
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90,
};
const _scales = {'thousand': 1000, 'million': 1000000};

enum _Last { none, unit, teen, ten, hundred, scale, and }

bool _isNumberWord(String w) =>
    _units.containsKey(w) || _teens.containsKey(w) || _tens.containsKey(w) || w == 'hundred' || _scales.containsKey(w);

/// Every amount said in words in [sentence], in order. Empty when there is none or one is unclear.
List<int> spokenNumbers(String sentence) {
  final words = sentence.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
  final found = <int>[];
  var total = 0;
  var current = 0;
  var last = _Last.none;
  var unclear = false;

  void finish() {
    if (last != _Last.none) found.add(total + current);
    total = 0;
    current = 0;
    last = _Last.none;
  }

  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    final next = i + 1 < words.length ? words[i + 1] : '';
    final afterBig = last == _Last.none || last == _Last.hundred || last == _Last.scale || last == _Last.and;
    if (_units.containsKey(w)) {
      if (!afterBig && last != _Last.ten) unclear = true;
      current += _units[w]!;
      last = _Last.unit;
    } else if (_teens.containsKey(w)) {
      if (!afterBig) unclear = true;
      current += _teens[w]!;
      last = _Last.teen;
    } else if (_tens.containsKey(w)) {
      if (!afterBig) unclear = true;
      current += _tens[w]!;
      last = _Last.ten;
    } else if (w == 'hundred') {
      if (current >= 100) unclear = true;
      current = (current == 0 ? 1 : current) * 100;
      last = _Last.hundred;
    } else if (_scales.containsKey(w)) {
      total += (current == 0 ? 1 : current) * _scales[w]!;
      current = 0;
      last = _Last.scale;
    } else if (w == 'a' && (next == 'hundred' || _scales.containsKey(next))) {
      // "a hundred": the one is understood
    } else if (w == 'and' && (last == _Last.hundred || last == _Last.scale) && _isNumberWord(next)) {
      last = _Last.and;
    } else {
      finish();
    }
  }
  finish();
  return unclear ? const [] : found;
}
