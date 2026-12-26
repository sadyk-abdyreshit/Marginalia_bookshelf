enum BookType { pdf, physical }

enum ReadingStatus { toRead, reading, finished }

class Book {
  final String id;
  final String title;
  final String author;
  final BookType type;
  final ReadingStatus status;
  final String? coverPath;
  final String? filePath;
  final int currentPage;
  final int totalPages;
  final DateTime lastReadAt;

  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.type,
    this.status = ReadingStatus.toRead,
    this.coverPath,
    this.filePath,
    this.currentPage = 0,
    this.totalPages = 0,
    required this.lastReadAt,
  });

  double get progress {
    if (type == BookType.physical || totalPages <= 0) return 0;
    return (currentPage / totalPages).clamp(0.0, 1.0);
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'title': title,
      'author': author,
      'type': type.name,
      'status': status.name,
      'cover_path': coverPath,
      'file_path': filePath,
      'current_page': currentPage,
      'total_pages': totalPages,
      'last_read_at': lastReadAt.millisecondsSinceEpoch,
    };
  }

  factory Book.fromMap(Map<String, Object?> map) {
    return Book(
      id: map['id'] as String,
      title: map['title'] as String,
      author: map['author'] as String,
      type: BookType.values.byName(map['type'] as String),
      status: ReadingStatus.values.byName(map['status'] as String),
      coverPath: map['cover_path'] as String?,
      filePath: map['file_path'] as String?,
      currentPage: map['current_page'] as int,
      totalPages: map['total_pages'] as int,
      lastReadAt: DateTime.fromMillisecondsSinceEpoch(
        map['last_read_at'] as int,
      ),
    );
  }

  Book copyWith({
    String? title,
    String? author,
    BookType? type,
    ReadingStatus? status,
    String? coverPath,
    String? filePath,
    int? currentPage,
    int? totalPages,
    DateTime? lastReadAt,
  }) {
    return Book(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      type: type ?? this.type,
      status: status ?? this.status,
      coverPath: coverPath ?? this.coverPath,
      filePath: filePath ?? this.filePath,
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      lastReadAt: lastReadAt ?? this.lastReadAt,
    );
  }
}
