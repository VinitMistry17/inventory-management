import 'dart:convert';
import 'dart:io';

import 'package:inventory_management/features/items/data/models/add_item_request_model.dart';
import 'package:inventory_management/features/items/data/models/category_model.dart';
import 'package:inventory_management/features/items/data/models/item_detail_model.dart';
import 'package:inventory_management/features/items/data/models/item_list_item_model.dart';
import 'package:inventory_management/features/items/data/models/item_response_model.dart';
import 'package:inventory_management/features/profile/data/models/profile_model.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

class ItemsLocalDatasource {
  Database? _database;

  Future<Database> get _db async {
    if (_database != null) return _database!;

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      ffi.sqfliteFfiInit();
      databaseFactory = ffi.databaseFactoryFfi;
    }

    final databasePath = await getDatabasesPath();
    _database = await openDatabase(
      path.join(databasePath, 'inventory_items.db'),
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE items (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,
            category_id INTEGER NOT NULL,
            purchase_date TEXT NOT NULL,
            has_expiry INTEGER NOT NULL,
            expiry_date TEXT,
            price_paid TEXT NOT NULL,
            location TEXT NOT NULL,
            qr_code TEXT NOT NULL,
            detail_json TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE local_metadata (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE categories (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,
            icon TEXT NOT NULL,
            is_custom INTEGER NOT NULL
          )
        ''');
        await _createPendingItemCreatesTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS categories (
              id INTEGER PRIMARY KEY,
              name TEXT NOT NULL,
              icon TEXT NOT NULL,
              is_custom INTEGER NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          await _createPendingItemCreatesTable(db);
        }
      },
    );
    return _database!;
  }

  Future<void> cacheItems(List<ItemListItemModel> items) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final item in items) {
        final existing = await txn.query(
          'items',
          columns: ['detail_json'],
          where: 'id = ?',
          whereArgs: [item.id],
          limit: 1,
        );
        final detailJson = existing.isEmpty
            ? null
            : existing.first['detail_json'] as String?;
        await txn.insert(
          'items',
          _itemValues(item, detailJson: detailJson),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await txn.insert('local_metadata', {
        'key': 'items_cache_initialized',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> cacheCategories(List<CategoryModel> categories) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final category in categories) {
        await txn.insert('categories', {
          'id': category.id,
          'name': category.name,
          'icon': category.icon,
          'is_custom': category.isCustom ? 1 : 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await txn.insert('local_metadata', {
        'key': 'categories_cache_initialized',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<bool> hasCategoriesCache() async {
    final db = await _db;
    final rows = await db.query(
      'local_metadata',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['categories_cache_initialized'],
      limit: 1,
    );
    return rows.isNotEmpty && rows.first['value'] == 'true';
  }

  Future<List<CategoryModel>> getCategories() async {
    final db = await _db;
    final rows = await db.query('categories', orderBy: 'name COLLATE NOCASE');
    return rows.map(CategoryModel.fromJson).toList();
  }

  Future<bool> hasItemsCache() async {
    final db = await _db;
    final rows = await db.query(
      'local_metadata',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['items_cache_initialized'],
      limit: 1,
    );
    return rows.isNotEmpty && rows.first['value'] == 'true';
  }

  Future<List<ItemListItemModel>> getItems({
    int? categoryId,
    String? search,
  }) async {
    final db = await _db;
    final rows = await db.query(
      'items',
      orderBy: 'expiry_date IS NULL, expiry_date ASC',
    );
    final normalizedSearch = search?.trim().toLowerCase() ?? '';
    return rows
        .where((row) {
          if (categoryId != null && row['category_id'] != categoryId) {
            return false;
          }
          if (normalizedSearch.isNotEmpty &&
              !(row['name'] as String).toLowerCase().contains(
                normalizedSearch,
              )) {
            return false;
          }
          return true;
        })
        .map(
          (row) =>
              ItemListItemModel.fromJson({...row, 'is_offline_copy': true}),
        )
        .toList();
  }

  Future<void> cacheItemDetail(ItemDetailModel item) async {
    final db = await _db;
    final existing = await db.query(
      'items',
      columns: ['detail_json'],
      where: 'id = ?',
      whereArgs: [item.id],
      limit: 1,
    );
    final listItem = ItemListItemModel(
      id: item.id,
      name: item.name,
      categoryId: item.categoryId,
      purchaseDate: item.purchaseDate,
      hasExpiry: item.hasExpiry,
      expiryDate: item.expiryDate,
      pricePaid: item.pricePaid,
      location: item.location,
      qrCode: item.qrCode,
    );
    await db.insert(
      'items',
      _itemValues(listItem, detailJson: jsonEncode(item.toJson())),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (existing.isEmpty) {
      await db.insert('local_metadata', {
        'key': 'items_cache_initialized',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<ItemDetailModel?> getItemDetail(int itemId) async {
    final db = await _db;
    final rows = await db.query(
      'items',
      columns: ['detail_json'],
      where: 'id = ?',
      whereArgs: [itemId],
      limit: 1,
    );
    if (rows.isEmpty || rows.first['detail_json'] == null) return null;
    return ItemDetailModel.fromJson(
      jsonDecode(rows.first['detail_json'] as String) as Map<String, dynamic>,
    );
  }

  Future<void> cacheCreatedItem(ItemResponseModel item) async {
    final db = await _db;
    await db.insert(
      'items',
      _itemValues(
        ItemListItemModel(
          id: item.id,
          name: item.name,
          categoryId: item.categoryId,
          purchaseDate: item.purchaseDate,
          hasExpiry: item.hasExpiry,
          expiryDate: item.expiryDate,
          pricePaid: item.pricePaid,
          location: item.location,
          qrCode: item.qrCode,
        ),
      ),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.insert('local_metadata', {
      'key': 'items_cache_initialized',
      'value': 'true',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> cacheProfile(ProfileModel profile) async {
    final db = await _db;
    await db.insert('local_metadata', {
      'key': 'profile_cache',
      'value': jsonEncode({
        'name': profile.name,
        'email': profile.email,
        'member_since': profile.memberSince,
        'total_items': profile.totalItems,
        'reminder_days_before': profile.reminderDaysBefore,
        'notifications_enabled': profile.notificationsEnabled,
      }),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<ProfileModel?> getCachedProfile() async {
    final db = await _db;
    final rows = await db.query(
      'local_metadata',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['profile_cache'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ProfileModel.fromJson(
      jsonDecode(rows.first['value']! as String) as Map<String, dynamic>,
    );
  }

  /// Stores a new item locally when the API cannot be reached. Attachments are
  /// copied to persistent app storage so they survive the picker cache being
  /// cleared before the next sync.
  Future<ItemResponseModel> queueItemCreate(
    AddItemRequestModel request, {
    required List<File> photos,
    File? document,
  }) async {
    final db = await _db;
    final pendingId = await db.insert('pending_item_creates', {
      'request_json': jsonEncode(request.toJson()),
      'photo_paths_json': '[]',
      'created_at': DateTime.now().toIso8601String(),
    });

    final copiedPhotos = await _copyAttachments(
      pendingId,
      photos,
      kind: 'photo',
    );
    final copiedDocument = document == null
        ? null
        : await _copyAttachment(pendingId, document, kind: 'document');

    await db.update(
      'pending_item_creates',
      {
        'photo_paths_json': jsonEncode(copiedPhotos),
        'document_path': copiedDocument,
      },
      where: 'id = ?',
      whereArgs: [pendingId],
    );

    final queuedItem = ItemResponseModel(
      id: -pendingId,
      name: request.name,
      categoryId: request.categoryId,
      purchaseDate: request.purchaseDate,
      hasExpiry: request.hasExpiry,
      expiryDate: request.expiryDate,
      pricePaid: request.pricePaid.toString(),
      location: request.location,
      qrCode: '',
    );
    await cacheCreatedItem(queuedItem);
    return queuedItem;
  }

  Future<List<PendingItemCreate>> getPendingItemCreates() async {
    final db = await _db;
    final rows = await db.query('pending_item_creates', orderBy: 'id ASC');
    return rows.map(PendingItemCreate.fromJson).toList();
  }

  Future<void> setPendingItemServerId(int pendingId, int serverItemId) async {
    final db = await _db;
    await db.update(
      'pending_item_creates',
      {'server_item_id': serverItemId},
      where: 'id = ?',
      whereArgs: [pendingId],
    );
  }

  Future<void> completePendingItemCreate(
    int pendingId,
    ItemResponseModel item,
  ) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'pending_item_creates',
        where: 'id = ?',
        whereArgs: [pendingId],
      );
      await txn.delete('items', where: 'id = ?', whereArgs: [-pendingId]);
    });
    await cacheCreatedItem(item);
    final directory = Directory(
      path.join(await getDatabasesPath(), 'pending_item_uploads', '$pendingId'),
    );
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }

  Future<void> updateItem(int itemId, AddItemRequestModel request) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'items',
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final existing = rows.first;
      final updated = <String, Object?>{
        ...existing,
        'name': request.name,
        'category_id': request.categoryId,
        'purchase_date': request.purchaseDate,
        'has_expiry': request.hasExpiry ? 1 : 0,
        'expiry_date': request.hasExpiry ? request.expiryDate : null,
        'price_paid': request.pricePaid.toString(),
        'location': request.location,
      };
      final detailJson = existing['detail_json'] as String?;
      if (detailJson != null) {
        final detail = jsonDecode(detailJson) as Map<String, dynamic>;
        detail.addAll(request.toJson());
        detail['expiry_date'] = request.hasExpiry ? request.expiryDate : null;
        updated['detail_json'] = jsonEncode(detail);
      }
      await txn.update('items', updated, where: 'id = ?', whereArgs: [itemId]);
    });
  }

  Future<void> deleteItem(int itemId) async {
    final db = await _db;
    await db.delete('items', where: 'id = ?', whereArgs: [itemId]);
  }

  Map<String, Object?> _itemValues(
    ItemListItemModel item, {
    String? detailJson,
  }) {
    return {
      'id': item.id,
      'name': item.name,
      'category_id': item.categoryId,
      'purchase_date': item.purchaseDate,
      'has_expiry': item.hasExpiry ? 1 : 0,
      'expiry_date': item.expiryDate,
      'price_paid': item.pricePaid,
      'location': item.location,
      'qr_code': item.qrCode,
      'detail_json': detailJson,
    };
  }

  Future<void> _createPendingItemCreatesTable(DatabaseExecutor db) {
    return db.execute('''
      CREATE TABLE IF NOT EXISTS pending_item_creates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        request_json TEXT NOT NULL,
        photo_paths_json TEXT NOT NULL,
        document_path TEXT,
        server_item_id INTEGER,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<List<String>> _copyAttachments(
    int pendingId,
    List<File> files, {
    required String kind,
  }) async {
    final paths = <String>[];
    for (final file in files) {
      paths.add(await _copyAttachment(pendingId, file, kind: kind));
    }
    return paths;
  }

  Future<String> _copyAttachment(
    int pendingId,
    File file, {
    required String kind,
  }) async {
    final directory = Directory(
      path.join(await getDatabasesPath(), 'pending_item_uploads', '$pendingId'),
    );
    await directory.create(recursive: true);
    final extension = path.extension(file.path);
    final destination = path.join(
      directory.path,
      '${kind}_${DateTime.now().microsecondsSinceEpoch}$extension',
    );
    await file.copy(destination);
    return destination;
  }
}

class PendingItemCreate {
  final int id;
  final AddItemRequestModel request;
  final List<String> photoPaths;
  final String? documentPath;
  final int? serverItemId;

  PendingItemCreate({
    required this.id,
    required this.request,
    required this.photoPaths,
    this.documentPath,
    this.serverItemId,
  });

  factory PendingItemCreate.fromJson(Map<String, Object?> json) {
    final requestJson =
        jsonDecode(json['request_json']! as String) as Map<String, dynamic>;
    return PendingItemCreate(
      id: json['id']! as int,
      request: AddItemRequestModel(
        name: requestJson['name'] as String,
        categoryId: requestJson['category_id'] as int,
        purchaseDate: requestJson['purchase_date'] as String,
        hasExpiry: requestJson['has_expiry'] == true,
        expiryDate: requestJson['expiry_date'] as String?,
        pricePaid: (requestJson['price_paid'] as num).toDouble(),
        location: requestJson['location'] as String,
      ),
      photoPaths: (jsonDecode(json['photo_paths_json']! as String) as List)
          .cast<String>(),
      documentPath: json['document_path'] as String?,
      serverItemId: json['server_item_id'] as int?,
    );
  }
}
