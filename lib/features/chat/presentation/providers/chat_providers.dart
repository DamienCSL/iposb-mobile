import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/driver_api_providers.dart';
import '../../data/datasources/chat_api_datasource.dart';

final chatApiDataSourceProvider = Provider<ChatApiDataSource>((ref) {
  return ChatApiDataSource(ref.watch(driverApiClientProvider));
});
