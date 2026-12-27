import 'dart:convert';

/// One highlighted line of text: a rectangle in PDF page coordinates.
class HighlightRect {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const HighlightRect(this.left, this.top, this.right, this.bottom);

  factory HighlightRect.fromList(List<dynamic> v) => HighlightRect(
    (v[0] as num).toDouble(),
    (v[1] as num).toDouble(),
    (v[2] as num).toDouble(),
    (v[3] as num).toDouble(),
  );

  List<double> toList() => [left, top, right, bottom];
}

class Highlight {
  final int? id;
  final String bookId;
  final int pageNumber;
  final String text;
  final List<HighlightRect> rects;

  /// The colour as an ARGB number, for example 0xFFFFF176.
  final int color;
  final DateTime createdAt;

  const Highlight({
    this.id,
    required this.bookId,
    required this.pageNumber,
    required this.text,
    required this.rects,
    required this.color,
    required this.createdAt,
  });

  /// A copy with the id the database gave it.
  Highlight withId(int newId) => Highlight(
    id: newId,
    bookId: bookId,
    pageNumber: pageNumber,
    text: text,
    rects: rects,
    color: color,
    createdAt: createdAt,
  );

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'book_id': bookId,
      'page_number': pageNumber,
      'text': text,
      'rects': jsonEncode([for (final r in rects) r.toList()]),
      'color': color,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory Highlight.fromMap(Map<String, Object?> map) {
    final raw = jsonDecode(map['rects'] as String) as List<dynamic>;
    return Highlight(
      id: map['id'] as int,
      bookId: map['book_id'] as String,
      pageNumber: map['page_number'] as int,
      text: map['text'] as String,
      rects: [
        for (final item in raw) HighlightRect.fromList(item as List<dynamic>),
      ],
      color: map['color'] as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    );
  }
}
