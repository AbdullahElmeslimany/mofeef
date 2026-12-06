import 'dart:developer';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/network/api_client.dart';
import '../datasources/auth_remote_data_source.dart';
import '../models/user_model.dart';

abstract class AuthRepository {
  Future<UserModel> login(String email, String password);
  Future<UserModel> register(Map<String, dynamic> data);
  Future<UserModel> getProfile();
  Future<void> updateProfile(Map<String, dynamic> data);
  Future<void> changePassword(String currentPassword, String newPassword);
  Future<void> logout();
  Future<void> clearSession();
  Future<void> deleteAccount();
  Future<void> forgotPassword(String email);
  Future<void> resetPassword({
    required String email,
    required String token,
    required String password,
    required String passwordConfirmation,
  });
  Future<String> resendVerificationEmail(String email);
  Future<Map<String, dynamic>> sendOtp({
    required String phone,
    required String purpose,
  });
  Future<UserModel> loginWithPhone({
    required String phone,
    required String code,
    String deviceName = 'flutter-mobile',
  });
  Future<UserModel> registerWithPhone({
    required String phone,
    required String code,
    required String firstName,
    required String lastName,
    String? email,
    int term = 1,
    String deviceName = 'flutter-mobile',
  });
  Future<String?> getSavedToken();
  Future<UserModel?> getSavedUser();
  Future<void> saveUser(UserModel user);
}

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remoteDataSource;
  final Ref _ref;

  AuthRepositoryImpl(this._remoteDataSource, this._ref);

  @override
  Future<UserModel> login(String email, String password) async {
    try {
      final user = await _remoteDataSource.login(email, password);
      final authStorage = _ref.read(safeAuthStorageProvider);
      if (user.token != null && user.token!.isNotEmpty) {
        await authStorage.writeToken(user.token!);
      }
      await authStorage.writeProfile(user.toJsonString());
      return user;
    } on Failure {
      rethrow;
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<UserModel> register(Map<String, dynamic> data) async {
    try {
      final authStorage = _ref.read(safeAuthStorageProvider);
      // Clean up any stale or invalid token first
      await authStorage.clearSession();

      final user = await _remoteDataSource.register(data);

      // If the register endpoint returned a token directly, persist it
      if (user.token != null && user.token!.isNotEmpty) {
        await authStorage.writeToken(user.token!);
        await authStorage.writeProfile(user.toJsonString());
      }

      return user;
    } on Failure {
      rethrow;
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<Map<String, dynamic>> sendOtp({
    required String phone,
    required String purpose,
  }) async {
    try {
      return await _remoteDataSource.sendOtp(phone: phone, purpose: purpose);
    } on Failure {
      rethrow;
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<UserModel> loginWithPhone({
    required String phone,
    required String code,
    String deviceName = 'flutter-mobile',
  }) async {
    try {
      final user = await _remoteDataSource.loginWithPhone(
        phone: phone,
        code: code,
        deviceName: deviceName,
      );
      final authStorage = _ref.read(safeAuthStorageProvider);
      if (user.token != null && user.token!.isNotEmpty) {
        await authStorage.writeToken(user.token!);
      }
      await authStorage.writeProfile(user.toJsonString());
      return user;
    } on Failure {
      rethrow;
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<UserModel> registerWithPhone({
    required String phone,
    required String code,
    required String firstName,
    required String lastName,
    String? email,
    int term = 1,
    String deviceName = 'flutter-mobile',
  }) async {
    try {
      final authStorage = _ref.read(safeAuthStorageProvider);
      await authStorage.clearSession();

      final user = await _remoteDataSource.registerWithPhone(
        phone: phone,
        code: code,
        firstName: firstName,
        lastName: lastName,
        email: email,
        term: term,
        deviceName: deviceName,
      );

      if (user.token != null && user.token!.isNotEmpty) {
        await authStorage.writeToken(user.token!);
        await authStorage.writeProfile(user.toJsonString());
      }
      return user;
    } on Failure {
      rethrow;
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<UserModel> getProfile() async {
    try {
      final token = await getSavedToken();
      final profile = await _remoteDataSource.getProfile();
      final userWithToken = UserModel(
        id: profile.id,
        name: profile.name,
        firstName: profile.firstName,
        lastName: profile.lastName,
        email: profile.email,
        phone: profile.phone,
        avatarUrl: profile.avatarUrl,
        role: profile.role,
        token: profile.token ?? token,
      );
      await saveUser(userWithToken);
      return userWithToken;
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<void> updateProfile(Map<String, dynamic> data) async {
    try {
      await _remoteDataSource.updateProfile(data);
      await getProfile();
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<void> changePassword(
      String currentPassword, String newPassword) async {
    try {
      await _remoteDataSource.changePassword(currentPassword, newPassword);
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<void> logout() async {
    try {
      await _remoteDataSource.logout();
    } finally {
      await clearSession();
    }
  }

  @override
  Future<void> clearSession() async {
    await _ref.read(safeAuthStorageProvider).clearSession();
  }

  @override
  Future<void> deleteAccount() async {
    try {
      await _remoteDataSource.deleteAccount();
      await _ref.read(safeAuthStorageProvider).clearSession();
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<void> forgotPassword(String email) async {
    try {
      await _remoteDataSource.forgotPassword(email);
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String token,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      await _remoteDataSource.resetPassword(
        email: email,
        token: token,
        password: password,
        passwordConfirmation: passwordConfirmation,
      );
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<String> resendVerificationEmail(String email) async {
    try {
      return await _remoteDataSource.resendVerificationEmail(email);
    } on Failure {
      rethrow;
    } on DioException catch (e) {
      throw ServerFailure.fromDioException(e);
    }
  }

  @override
  Future<String?> getSavedToken() async {
    return await _ref.read(safeAuthStorageProvider).readToken();
  }

  @override
  Future<UserModel?> getSavedUser() async {
    try {
      final str = await _ref.read(safeAuthStorageProvider).readProfile();
      if (str != null && str.isNotEmpty) {
        return UserModel.fromJsonString(str);
      }
    } catch (e) {
      log('⚠️ [AuthRepository] Failed to parse saved user: $e');
    }
    return null;
  }

  @override
  Future<void> saveUser(UserModel user) async {
    await _ref.read(safeAuthStorageProvider).writeProfile(user.toJsonString());
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    ref.watch(authRemoteDataSourceProvider),
    ref,
  );
});
