import 'dart:math';

/// A Money block in a note: a starting amount and the lines taken from it or added to it. Amounts are whole
/// cents so that sums are exact. Saved in the note's content as
///   "money": { "<id>": { "name", "currency", "start", "entries": [ {"id","date","desc","cents","out"} ] } }
/// and in the text as an embed `{"insert": {"money": "<id>"}}`. The web app uses the same shape.

/// The largest amount accepted (in cents): far above any real ledger, far below where sums lose exactness.
const maxCents = 100000000000000;

/// A typed amount ("1,250.50") as cents. Null when it is not a plain, non-negative amount with at most two
/// decimals.
int? parseAmount(String text) {
  final t = text.trim().replaceAll(',', '');
  final m = RegExp(r'^(\d{1,12})(?:\.(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final cents = int.parse(m.group(1)!) * 100 + int.parse((m.group(2) ?? '').padRight(2, '0'));
  return cents <= maxCents ? cents : null;
}

/// 125050 becomes "1,250.50", 24500 becomes "245".
String formatCents(int cents) {
  final v = cents.abs();
  final whole = (v ~/ 100).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  final rest = v % 100;
  return '${cents < 0 ? '-' : ''}$whole${rest == 0 ? '' : '.${rest.toString().padLeft(2, '0')}'}';
}

String dateText(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

final _random = Random.secure();
String newEntryId() => List.generate(12, (_) => _random.nextInt(16).toRadixString(16)).join();

class MoneyEntry {
  final String id;
  final String date;
  final String description;

  /// Always positive; [isOut] says which way the money went.
  final int cents;
  final bool isOut;
  const MoneyEntry({required this.id, required this.date, required this.description, required this.cents, required this.isOut});

  Map<String, dynamic> toMap() => {'id': id, 'date': date, 'desc': description, 'cents': cents, 'out': isOut};

  static MoneyEntry? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final cents = raw['cents'];
    if (id is! String || cents is! num || cents < 0 || cents > maxCents) return null;
    return MoneyEntry(
      id: id,
      date: raw['date'] is String ? raw['date'] as String : '',
      description: raw['desc'] is String ? raw['desc'] as String : '',
      cents: cents.round(),
      isOut: raw['out'] != false,
    );
  }
}

class MoneyBlock {
  final String name;
  final String currency;
  final int startCents;

  /// Oldest first.
  final List<MoneyEntry> entries;
  const MoneyBlock({required this.name, required this.currency, required this.startCents, required this.entries});

  int get balanceCents => entries.fold(startCents, (sum, e) => sum + (e.isOut ? -e.cents : e.cents));

  MoneyBlock copyWith({String? name, String? currency, int? startCents, List<MoneyEntry>? entries}) => MoneyBlock(
        name: name ?? this.name,
        currency: currency ?? this.currency,
        startCents: startCents ?? this.startCents,
        entries: entries ?? this.entries,
      );

  MoneyBlock add(MoneyEntry entry) => copyWith(entries: [...entries, entry]);
  MoneyBlock update(MoneyEntry entry) => copyWith(entries: [for (final e in entries) e.id == entry.id ? entry : e]);
  MoneyBlock remove(String id) => copyWith(entries: [for (final e in entries) if (e.id != id) e]);

  Map<String, dynamic> toMap() => {
        'name': name,
        'currency': currency,
        'start': startCents,
        'entries': [for (final e in entries) e.toMap()],
      };

  factory MoneyBlock.fromMap(Map<dynamic, dynamic> raw) {
    final start = raw['start'];
    final list = raw['entries'];
    return MoneyBlock(
      name: raw['name'] is String ? raw['name'] as String : 'Money',
      currency: raw['currency'] is String ? raw['currency'] as String : '',
      startCents: start is num && start.abs() <= maxCents ? start.round() : 0,
      entries: list is List ? [for (final e in list) MoneyEntry.fromMap(e)].whereType<MoneyEntry>().toList() : [],
    );
  }
}
