import 'package:inventory_management/core/network/network_status.dart';
import 'package:inventory_management/features/items/data/datasources/items_local_datasource.dart';
import '../../domain/repositories/home_repository.dart';
import '../datasources/home_remote_datasource.dart';
import '../models/dashboard_model.dart';

class HomeRepositoryImpl implements HomeRepository {
  final HomeRemoteDatasource remoteDatasource;
  final ItemsLocalDatasource localDatasource;
  final NetworkStatus networkStatus;

  HomeRepositoryImpl(
    this.remoteDatasource,
    this.localDatasource, {
    NetworkStatus? networkStatus,
  }) : networkStatus = networkStatus ?? NetworkStatus();

  @override
  Future<DashboardModel> getDashboard() async {
    if (!await networkStatus.isOnline) return _offlineDashboard();
    try {
      return await remoteDatasource.getDashboard();
    } catch (_) {
      return _offlineDashboard();
    }
  }

  Future<DashboardModel> _offlineDashboard() async {
    final items = await localDatasource.getItems();
    final today = DateTime.now();
    final itemsWithExpiry =
        items.where((item) => item.expiryDate != null).toList()
          ..sort((a, b) => a.expiryDate!.compareTo(b.expiryDate!));
    final topItem = itemsWithExpiry.isEmpty ? null : itemsWithExpiry.first;
    final daysLeft = topItem == null
        ? null
        : DateTime.parse(topItem.expiryDate!).difference(today).inDays;

    return DashboardModel(
      totalItems: items.length,
      itemsNeedingAttention: itemsWithExpiry.where((item) {
        final expiry = DateTime.parse(item.expiryDate!);
        return expiry.difference(today).inDays <= 30;
      }).length,
      recentItems: items
          .take(5)
          .map(
            (item) => RecentItemModel(
              id: item.id,
              name: item.name,
              categoryId: item.categoryId,
              expiryDate: item.expiryDate,
            ),
          )
          .toList(),
      topAlert: topItem == null
          ? null
          : TopAlertModel(name: topItem.name, daysLeft: daysLeft!),
    );
  }
}
