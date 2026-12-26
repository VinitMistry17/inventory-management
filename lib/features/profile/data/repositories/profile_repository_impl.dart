import 'package:inventory_management/core/errors/app_exception.dart';
import 'package:inventory_management/core/network/network_status.dart';
import 'package:inventory_management/features/items/data/datasources/items_local_datasource.dart';
import '../../domain/repositories/profile_repository.dart';
import '../datasources/profile_remote_datasource.dart';
import '../models/profile_model.dart';

class ProfileRepositoryImpl implements ProfileRepository {
  final ProfileRemoteDatasource remoteDatasource;
  final ItemsLocalDatasource localDatasource;
  final NetworkStatus networkStatus;

  ProfileRepositoryImpl(
    this.remoteDatasource,
    this.localDatasource, {
    NetworkStatus? networkStatus,
  }) : networkStatus = networkStatus ?? NetworkStatus();

  @override
  Future<ProfileModel> getProfile() async {
    if (!(await networkStatus.isOnline)) return _getCachedProfile();
    try {
      final profile = await remoteDatasource.getProfile();
      await localDatasource.cacheProfile(profile);
      return profile;
    } catch (_) {
      return _getCachedProfile();
    }
  }

  Future<ProfileModel> _getCachedProfile() async {
    final profile = await localDatasource.getCachedProfile();
    if (profile != null) return profile;
    throw AppException(message: 'Profile is not available offline yet.');
  }

  @override
  Future<void> updateNotifications(bool enabled) =>
      remoteDatasource.updateNotifications(enabled);

  @override
  Future<void> updateReminderTiming(int daysBefore) =>
      remoteDatasource.updateReminderTiming(daysBefore);

  @override
  Future<void> logout() => remoteDatasource.logout();
}
