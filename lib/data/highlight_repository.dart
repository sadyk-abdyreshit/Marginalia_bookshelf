import '../models/highlight.dart';
import 'app_database.dart';

class HighlightRepository {
  Future<List<Highlight>> forBook(String bookId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'highlights',
      where: 'book_id = ?',
      whereArgs: [bookId],
      orderBy: 'created_at ASC',
    );
    return rows.map(Highlight.fromMap).toList();
  }

  /// Saves a highlight and returns it with its new id.
  Future<Highlight> insert(Highlight highlight) async {
    final db = await AppDatabase.instance.database;
    final id = await db.insert('highlights', highlight.toMap());
    return highlight.withId(id);
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('highlights', where: 'id = ?', whereArgs: [id]);
  }
}
