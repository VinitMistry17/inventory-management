import 'dart:io';

import 'package:inventory_management/core/errors/app_exception.dart';
import 'package:inventory_management/core/network/network_status.dart';
import 'package:inventory_management/features/items/data/datasources/items_remote_datasource.dart';
import 'package:inventory_management/features/items/data/datasources/items_local_datasource.dart';
import 'package:inventory_management/features/items/data/models/add_item_request_model.dart';
import 'package:inventory_management/features/items/data/models/category_model.dart';
import 'package:inventory_management/features/items/data/models/document_upload_response_model.dart';
import 'package:inventory_management/features/items/data/models/item_detail_model.dart';
import 'package:inventory_management/features/items/data/models/item_list_item_model.dart';
import 'package:inventory_management/features/items/data/models/item_response_model.dart';
import 'package:inventory_management/features/items/data/models/photo_upload_response_model.dart';
import 'package:inventory_management/features/items/domain/repositories/items_repository.dart';

class ItemsRepositoryImpl implements ItemsRepository {
  final ItemsRemoteDatasource remoteDatasource;
  final ItemsLocalDatasource localDatasource;
  final NetworkStatus networkStatus;
  bool _isSyncingPendingItems = false;
  ItemsRepositoryImpl(
    this.remoteDatasource,
    this.localDatasource, {
    NetworkStatus? networkStatus,
  }) : networkStatus = networkStatus ?? NetworkStatus();

  @override
  Future<List<CategoryModel>> getCategories() {
    return _getCategories();
  }

  Future<List<CategoryModel>> _getCategories() async {
    if (!(await networkStatus.isOnline)) {
      if (await localDatasource.hasCategoriesCache()) {
        return localDatasource.getCategories();
      }
      return <CategoryModel>[];
    }
    try {
      final categories = await remoteDatasource.getCategories();
      try {
        await localDatasource.cacheCategories(categories);
      } catch (_) {
        // The API response remains usable when local caching fails.
      }
      return categories;
    } catch (_) {
      try {
        if (await localDatasource.hasCategoriesCache()) {
          return localDatasource.getCategories();
        }
      } catch (_) {
        // Preserve the original API error when the local database is unavailable.
      }
      rethrow;
    }
  }

  @override
  Future<ItemResponseModel> createItem(
    AddItemRequestModel request, {
    List<File> photos = const [],
    File? document,
  }) {
    return _createItem(request, photos: photos, document: document);
  }

  Future<ItemResponseModel> _createItem(
    AddItemRequestModel request, {
    required List<File> photos,
    File? document,
  }) async {
    try {
      final item = await remoteDatasource.createItem(request);
      try {
        await localDatasource.cacheCreatedItem(item);
      } catch (_) {
        // A local cache failure should not turn a successful API create into a failure.
      }
      return item;
    } on NetworkException {
      return localDatasource.queueItemCreate(
        request,
        photos: photos,
        document: document,
      );
    }
  }

  @override
  Future<bool> syncPendingItemCreates() async {
    if (_isSyncingPendingItems) return false;
    if (!(await networkStatus.isOnline)) return false;
    _isSyncingPendingItems = true;
    var syncedAny = false;
    try {
      final pendingItems = await localDatasource.getPendingItemCreates();
      for (final pending in pendingItems) {
        ItemResponseModel item;
        try {
          if (pending.serverItemId == null) {
            item = await remoteDatasource.createItem(pending.request);
            await localDatasource.setPendingItemServerId(pending.id, item.id);
          } else {
            item = _itemFromPending(pending, pending.serverItemId!);
          }

          if (pending.photoPaths.isNotEmpty) {
            await remoteDatasource.uploadPhotos(
              item.id,
              pending.photoPaths.map(File.new).toList(),
            );
          }
          if (pending.documentPath != null) {
            await remoteDatasource.uploadDocument(
              item.id,
              File(pending.documentPath!),
            );
          }
          await localDatasource.completePendingItemCreate(pending.id, item);
          syncedAny = true;
        } catch (_) {
          // Keep this operation queued. It will be retried on the next timer,
          // app launch, or item-list refresh.
          return syncedAny;
        }
      }
    } finally {
      _isSyncingPendingItems = false;
    }
    return syncedAny;
  }

  ItemResponseModel _itemFromPending(PendingItemCreate pending, int itemId) {
    return ItemResponseModel(
      id: itemId,
      name: pending.request.name,
      categoryId: pending.request.categoryId,
      purchaseDate: pending.request.purchaseDate,
      hasExpiry: pending.request.hasExpiry,
      expiryDate: pending.request.expiryDate,
      pricePaid: pending.request.pricePaid.toString(),
      location: pending.request.location,
      qrCode: '',
    );
  }

  @override
  Future<PhotoUploadResponseModel> uploadPhotos(int itemId, List<File> photos) {
    return remoteDatasource.uploadPhotos(itemId, photos);
  }

  @override
  Future<DocumentUploadResponseModel> uploadDocument(
    int itemId,
    File document,
  ) {
    return remoteDatasource.uploadDocument(itemId, document);
  }

  @override
  Future<CategoryModel> createCategory(String name) {
    return _createCategory(name);
  }

  Future<CategoryModel> _createCategory(String name) async {
    final category = await remoteDatasource.createCategory(name);
    try {
      final categories = await localDatasource.getCategories();
      await localDatasource.cacheCategories([...categories, category]);
    } catch (_) {
      // The server is authoritative; retain its successful create result.
    }
    return category;
  }

  @override
  Future<ItemDetailModel> getItemDetail(int itemId) {
    return _getItemDetail(itemId);
  }

  Future<ItemDetailModel> _getItemDetail(int itemId) async {
    if (!(await networkStatus.isOnline)) {
      final cachedItem = await localDatasource.getItemDetail(itemId);
      if (cachedItem != null) return cachedItem;
      throw AppException(message: 'This item is not available offline yet.');
    }
    try {
      final item = await remoteDatasource.getItemDetail(itemId);
      try {
        await localDatasource.cacheItemDetail(item);
      } catch (_) {
        // The API response remains usable when local caching fails.
      }
      return item;
    } catch (_) {
      try {
        final cachedItem = await localDatasource.getItemDetail(itemId);
        if (cachedItem != null) return cachedItem;
      } catch (_) {
        // Preserve the original API error when the local database is unavailable.
      }
      rethrow;
    }
  }

  @override
  Future<void> deleteItem(int itemId) {
    return _deleteItem(itemId);
  }

  Future<void> _deleteItem(int itemId) async {
    await remoteDatasource.deleteItem(itemId);
    try {
      await localDatasource.deleteItem(itemId);
    } catch (_) {
      // The server is authoritative; retain its successful delete result.
    }
  }

  @override
  Future<List<ItemListItemModel>> getItems({int? categoryId, String? search}) {
    return _getItems(categoryId: categoryId, search: search);
  }

  Future<List<ItemListItemModel>> _getItems({
    int? categoryId,
    String? search,
  }) async {
    if (!(await networkStatus.isOnline)) {
      if (await localDatasource.hasItemsCache()) {
        return localDatasource.getItems(categoryId: categoryId, search: search);
      }
      return <ItemListItemModel>[];
    }
    try {
      final items = await remoteDatasource.getItems(
        categoryId: categoryId,
        search: search,
      );
      try {
        await localDatasource.cacheItems(items);
      } catch (_) {
        // The API response remains usable when local caching fails.
      }
      return items;
    } catch (_) {
      try {
        if (await localDatasource.hasItemsCache()) {
          return localDatasource.getItems(
            categoryId: categoryId,
            search: search,
          );
        }
      } catch (_) {
        // Preserve the original API error when the local database is unavailable.
      }
      rethrow;
    }
  }

  @override
  Future<void> updateItem(int itemId, AddItemRequestModel request) {
    return _updateItem(itemId, request);
  }

  Future<void> _updateItem(int itemId, AddItemRequestModel request) async {
    await remoteDatasource.updateItem(itemId, request);
    try {
      await localDatasource.updateItem(itemId, request);
    } catch (_) {
      // The server is authoritative; retain its successful update result.
    }
  }
}
