import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../models/book.dart';
import 'app_database.dart';

class BookRepository {
  Future<List<Book>> getAll() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('books', orderBy: 'last_read_at DESC');
    return rows.map(Book.fromMap).toList();
  }

  Future<void> insert(Book book) async {
    final db = await AppDatabase.instance.database;
    await db.insert(
      'books',
      book.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Saves reading progress. Only the values you pass are changed.
  Future<void> updateProgress(
    String id, {
    int? currentPage,
    int? totalPages,
  }) async {
    final db = await AppDatabase.instance.database;
    final values = <String, Object?>{
      'last_read_at': DateTime.now().millisecondsSinceEpoch,
    };
    if (currentPage != null) values['current_page'] = currentPage;
    if (totalPages != null) values['total_pages'] = totalPages;

    await db.update('books', values, where: 'id = ?', whereArgs: [id]);
  }

  /// Removes the book, its highlights, and its copied PDF and cover files.
  Future<void> delete(Book book) async {
    final db = await AppDatabase.instance.database;
    await db.delete('books', where: 'id = ?', whereArgs: [book.id]);
    await db.delete('highlights', where: 'book_id = ?', whereArgs: [book.id]);

    await _deleteFileIfExists(book.filePath);
    await _deleteFileIfExists(book.coverPath);
  }

  Future<void> _deleteFileIfExists(String? path) async {
    if (path == null) return;
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
