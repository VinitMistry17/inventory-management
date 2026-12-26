import 'package:inventory_management/core/network/network_status.dart';
import 'package:inventory_management/features/items/data/datasources/items_local_datasource.dart';
import '../../domain/repositories/alerts_repository.dart';
import '../datasources/alerts_remote_datasource.dart';
import '../models/alert_model.dart';

class AlertsRepositoryImpl implements AlertsRepository {
  final AlertsRemoteDatasource remoteDatasource;
  final ItemsLocalDatasource localDatasource;
  final NetworkStatus networkStatus;

  AlertsRepositoryImpl(
    this.remoteDatasource,
    this.localDatasource, {
    NetworkStatus? networkStatus,
  }) : networkStatus = networkStatus ?? NetworkStatus();

  @override
  Future<List<AlertModel>> getAlerts() async {
    if (!(await networkStatus.isOnline)) return _offlineAlerts();
    try {
      return await remoteDatasource.getAlerts();
    } catch (_) {
      return _offlineAlerts();
    }
  }

  Future<List<AlertModel>> _offlineAlerts() async {
    final today = DateTime.now();
    final items = await localDatasource.getItems();
    final alerts =
        items
            .where((item) => item.expiryDate != null)
            .map((item) {
              final daysLeft = DateTime.parse(
                item.expiryDate!,
              ).difference(today).inDays;
              return AlertModel(
                itemId: item.id,
                name: item.name,
                categoryId: item.categoryId,
                expiryDate: item.expiryDate!,
                daysLeft: daysLeft,
                status: daysLeft <= 0
                    ? 'expired'
                    : daysLeft <= 30
                    ? 'warning'
                    : 'ok',
              );
            })
            .where((alert) => alert.status != 'ok')
            .toList()
          ..sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return alerts;
  }
}
