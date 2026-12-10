import 'package:dio/dio.dart';

import '../../../core/network/error_mapper.dart';
import '../../../core/network/network_client.dart';
import '../../authentication/data/auth_providers.dart';
import '../domain/evn_tier_calculator.dart';
import 'models/energy_models.dart';

abstract class EnergyRepository {
  Future<EnergyAnalyticsModel> getHomeEnergyAnalytics({
    String? homeId,
    String period = '30D',
  });

  Future<DemandResponseSettingsModel> getDemandResponseSettings({
    String? homeId,
  });

  Future<DemandResponseSettingsModel> updateDemandResponseSettings({
    String? homeId,
    required DemandResponseSettingsModel settings,
  });

  Future<DemandResponseEvaluationModel> evaluateDemandResponse({
    String? homeId,
    double? simulatedWatts,
  });
}

class ApiEnergyRepository implements EnergyRepository {
  ApiEnergyRepository(this._client, {String? Function()? getHomeId})
    : _getHomeId = getHomeId;

  final NetworkClient _client;
  final String? Function()? _getHomeId;
  DemandResponseSettingsModel _mockSettings = const DemandResponseSettingsModel(
    enabled: true,
    peakThresholdWatts: 4000,
    mode: 'AUTO_SHED',
  );

  Future<String?> _resolveHomeId(String? homeId) async {
    String? targetHomeId = homeId ?? _getHomeId?.call();
    if (targetHomeId != null && targetHomeId.isNotEmpty) {
      return targetHomeId;
    }
    final homesRes = await _client.get<dynamic>('/api/v1/homes/my-homes');
    final rawHomes = homesRes.data;
    final homesBody = rawHomes is Map
        ? (rawHomes['result'] ?? rawHomes['data'])
        : (rawHomes is List ? rawHomes : null);
    if (homesBody is List && homesBody.isNotEmpty) {
      final first = homesBody.first;
      if (first is Map) {
        targetHomeId = (first['homeId'] ?? first['id'])?.toString();
      }
    }
    return targetHomeId;
  }

  @override
  Future<EnergyAnalyticsModel> getHomeEnergyAnalytics({
    String? homeId,
    String period = '30D',
  }) async {
    if (kUseMockData) return buildMockAnalytics(period);
    try {
      final targetHomeId = await _resolveHomeId(homeId);
      if (targetHomeId != null && targetHomeId.isNotEmpty) {
        final response = await _client.get<dynamic>(
          '/api/v1/homes/$targetHomeId/energy',
          queryParameters: {'period': period},
        );

        final raw = response.data;
        final data = raw is Map ? (raw['result'] ?? raw['data'] ?? raw) : null;

        if (data is Map<String, dynamic>) {
          return EnergyAnalyticsModel.fromJson(data);
        }
      }
    } on DioException catch (error) {
      throw mapDioException(error);
    }
    throw StateError('Không có dữ liệu điện năng cho nhà hiện tại.');
  }

  @override
  Future<DemandResponseSettingsModel> getDemandResponseSettings({
    String? homeId,
  }) async {
    if (kUseMockData) return _mockSettings.copyWith(homeId: homeId);
    try {
      final targetHomeId = await _resolveHomeId(homeId);
      if (targetHomeId != null && targetHomeId.isNotEmpty) {
        final response = await _client.get<dynamic>(
          '/api/v1/homes/$targetHomeId/dr/settings',
        );
        final raw = response.data;
        final data = raw is Map ? (raw['result'] ?? raw['data'] ?? raw) : null;
        if (data is Map) {
          return DemandResponseSettingsModel.fromJson(
            Map<String, dynamic>.from(data),
          );
        }
      }
    } on DioException catch (error) {
      throw mapDioException(error);
    }
    throw StateError('Không tải được cấu hình bảo vệ quá tải.');
  }

  @override
  Future<DemandResponseSettingsModel> updateDemandResponseSettings({
    String? homeId,
    required DemandResponseSettingsModel settings,
  }) async {
    if (kUseMockData) {
      _mockSettings = settings.copyWith(homeId: homeId);
      return _mockSettings;
    }
    try {
      final targetHomeId = await _resolveHomeId(homeId);
      if (targetHomeId == null || targetHomeId.isEmpty) {
        throw StateError('Chưa chọn nhà để lưu cấu hình bảo vệ quá tải.');
      }
      final response = await _client.put<dynamic>(
        '/api/v1/homes/$targetHomeId/dr/settings',
        data: settings.toJson(),
      );
      final raw = response.data;
      final data = raw is Map ? (raw['result'] ?? raw['data'] ?? raw) : null;
      if (data is Map) {
        return DemandResponseSettingsModel.fromJson(
          Map<String, dynamic>.from(data),
        );
      }
      throw StateError('Không nhận được cấu hình bảo vệ quá tải đã lưu.');
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  @override
  Future<DemandResponseEvaluationModel> evaluateDemandResponse({
    String? homeId,
    double? simulatedWatts,
  }) async {
    if (kUseMockData) {
      final watts = simulatedWatts ?? 2400.0;
      final threshold = _mockSettings.peakThresholdWatts;
      final excess = (watts - threshold).clamp(0.0, double.infinity);
      final shedding =
          excess > 0 &&
          _mockSettings.enabled &&
          _mockSettings.mode == 'AUTO_SHED';
      return DemandResponseEvaluationModel(
        totalCurrentWatts: watts,
        peakThresholdWatts: threshold,
        excessWatts: excess,
        status: shedding
            ? 'PEAK_SHEDDING_EXECUTED'
            : excess > 0
            ? 'PEAK_ALERT'
            : 'NORMAL',
        sheddedDevices: shedding ? const ['Smart LED RGB Strip'] : const [],
        wattsSaved: shedding ? excess : 0,
        message: shedding
            ? 'Đã tự động cắt tải thiết bị phụ bảo vệ an toàn.'
            : excess > 0
            ? 'Công suất vượt ngưỡng đã đặt.'
            : 'Công suất trong ngưỡng an toàn.',
      );
    }
    try {
      final targetHomeId = await _resolveHomeId(homeId);
      if (targetHomeId != null && targetHomeId.isNotEmpty) {
        final response = await _client.dio.post<dynamic>(
          '/api/v1/homes/$targetHomeId/dr/evaluate',
          queryParameters: simulatedWatts != null
              ? {'simulatedWatts': simulatedWatts}
              : null,
        );
        final raw = response.data;
        final data = raw is Map ? (raw['result'] ?? raw['data'] ?? raw) : null;
        if (data is Map) {
          return DemandResponseEvaluationModel.fromJson(
            Map<String, dynamic>.from(data),
          );
        }
      }
    } on DioException catch (error) {
      throw mapDioException(error);
    }
    throw StateError('Không nhận được kết quả đánh giá phụ tải.');
  }

  static EnergyAnalyticsModel buildMockAnalytics(String period) {
    double totalKwh;
    List<EnergyTimeSeriesPointModel> timeSeries;

    switch (period) {
      case '24H':
        totalKwh = 18.6;
        timeSeries = [
          const EnergyTimeSeriesPointModel(
            timestamp: '00:00',
            label: '00h',
            kwh: 0.8,
            costVnd: 1800,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: '04:00',
            label: '04h',
            kwh: 0.5,
            costVnd: 1100,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: '08:00',
            label: '08h',
            kwh: 2.4,
            costVnd: 5400,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: '12:00',
            label: '12h',
            kwh: 4.6,
            costVnd: 10500,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: '16:00',
            label: '16h',
            kwh: 3.1,
            costVnd: 7100,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: '20:00',
            label: '20h',
            kwh: 5.2,
            costVnd: 11900,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: '23:00',
            label: '23h',
            kwh: 2.0,
            costVnd: 4600,
          ),
        ];
        break;
      case '7D':
        totalKwh = 84.5;
        timeSeries = [
          const EnergyTimeSeriesPointModel(
            timestamp: 'T2',
            label: 'Thứ 2',
            kwh: 12.4,
            costVnd: 28000,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'T3',
            label: 'Thứ 3',
            kwh: 11.2,
            costVnd: 25300,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'T4',
            label: 'Thứ 4',
            kwh: 13.8,
            costVnd: 31200,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'T5',
            label: 'Thứ 5',
            kwh: 10.5,
            costVnd: 23800,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'T6',
            label: 'Thứ 6',
            kwh: 14.1,
            costVnd: 32000,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'T7',
            label: 'Thứ 7',
            kwh: 11.5,
            costVnd: 26100,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'CN',
            label: 'CN',
            kwh: 11.0,
            costVnd: 25000,
          ),
        ];
        break;
      case '30D':
      default:
        totalKwh = 248.5;
        timeSeries = [
          const EnergyTimeSeriesPointModel(
            timestamp: 'W1',
            label: 'Tuần 1',
            kwh: 58.2,
            costVnd: 132000,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'W2',
            label: 'Tuần 2',
            kwh: 64.1,
            costVnd: 148000,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'W3',
            label: 'Tuần 3',
            kwh: 61.8,
            costVnd: 143000,
          ),
          const EnergyTimeSeriesPointModel(
            timestamp: 'W4',
            label: 'Tuần 4',
            kwh: 64.4,
            costVnd: 152000,
          ),
        ];
        break;
    }

    final split = computeEvnCostSplit(totalKwh);

    final breakdown = [
      DeviceEnergyBreakdownModel(
        deviceId: 'dev-ac-01',
        deviceName: 'Điều hòa Daikin Inverter',
        deviceType: 'AIR_CONDITIONER',
        roomName: 'Phòng Khách',
        kwh: totalKwh * 0.48,
        percentage: 48.0,
        costVnd: split.totalCostWithVatVnd * 0.48,
        totalOnHours: 124.5,
        wattage: 1800,
      ),
      DeviceEnergyBreakdownModel(
        deviceId: 'dev-wh-01',
        deviceName: 'Bình Nước Nóng Ariston',
        deviceType: 'WATER_HEATER',
        roomName: 'Phòng Tắm Master',
        kwh: totalKwh * 0.24,
        percentage: 24.0,
        costVnd: split.totalCostWithVatVnd * 0.24,
        totalOnHours: 42.0,
        wattage: 2500,
      ),
      DeviceEnergyBreakdownModel(
        deviceId: 'dev-fridge-01',
        deviceName: 'Tủ Lạnh Hitachi Side-by-Side',
        deviceType: 'REFRIGERATOR',
        roomName: 'Bếp Ăn',
        kwh: totalKwh * 0.16,
        percentage: 16.0,
        costVnd: split.totalCostWithVatVnd * 0.16,
        totalOnHours: 720.0,
        wattage: 150,
      ),
      DeviceEnergyBreakdownModel(
        deviceId: 'dev-light-01',
        deviceName: 'Hệ Thống Đèn Chùm & Downlight',
        deviceType: 'LIGHT',
        roomName: 'Toàn Ngôi Nhà',
        kwh: totalKwh * 0.08,
        percentage: 8.0,
        costVnd: split.totalCostWithVatVnd * 0.08,
        totalOnHours: 186.0,
        wattage: 120,
      ),
      DeviceEnergyBreakdownModel(
        deviceId: 'dev-other-01',
        deviceName: 'Thiết Bị Khác & Cắm Chờ',
        deviceType: 'OTHER',
        roomName: 'Các Phòng',
        kwh: totalKwh * 0.04,
        percentage: 4.0,
        costVnd: split.totalCostWithVatVnd * 0.04,
        totalOnHours: 540.0,
        wattage: 80,
      ),
    ];

    return EnergyAnalyticsModel(
      summary: EnergySummaryModel(
        totalKwh: totalKwh,
        estimatedCostVnd: split.totalCostWithVatVnd,
        currentTier: split.computedTier,
        projectedMonthKwh: totalKwh * 1.15,
        projectedMonthCostVnd: split.totalCostWithVatVnd * 1.18,
        comparisonLastPeriodPercent: -6.4,
        period: period,
        activeDeviceCount: 8,
        totalDeviceCount: 14,
      ),
      timeSeries: timeSeries,
      breakdown: breakdown,
    );
  }
}
