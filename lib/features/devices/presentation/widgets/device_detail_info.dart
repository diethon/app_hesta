import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/network_client.dart';

final deviceDetailInfoProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, String>((ref, id) async {
      final cancellation = CancelToken();
      ref.onDispose(cancellation.cancel);
      final response = await ref
          .watch(cloudApiClientProvider)
          .get<Map<String, dynamic>>(
            '/api/v1/devices/${Uri.encodeComponent(id)}',
            cancelToken: cancellation,
          );
      final result = response.data?['result'];
      return result is Map<String, dynamic> ? result : null;
    });
