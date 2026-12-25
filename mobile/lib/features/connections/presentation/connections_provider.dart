import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/features/connections/data/connection_repository.dart';
import 'package:private_connect/features/connections/domain/connection_model.dart';

final connectionsOverviewProvider = FutureProvider.autoDispose<ConnectionsOverview>((ref) async {
  return ref.watch(connectionRepositoryProvider).getConnections();
});
