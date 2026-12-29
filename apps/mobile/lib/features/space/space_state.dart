import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/auth_state.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';

final signedInProvider = Provider<bool>((ref) {
  final state = ref.watch(authenticationControllerProvider);
  return state is Authenticated || state is AuthenticationRefreshFailure;
});

final spaceProvider = FutureProvider.autoDispose<Space?>((ref) async {
  if (!ref.watch(signedInProvider)) return null;
  final dio = ref.watch(authenticatedDioProvider);
  final response = await dio.get<Map<String, dynamic>>('/spaces/current');
  final id = response.data?['id'] as String?;
  if (id == null) return null;
  final members = await dio.get<List<dynamic>>('/spaces/$id/members');
  return Space(id, members.data!.length, response.data!['can_invite'] == true);
}, retry: (_, _) => null);

/// The outstanding invitation's ID and expiry, or null when there is none.
final invitationProvider = FutureProvider.autoDispose
    .family<Invitation?, String>((ref, space) async {
      final response = await ref
          .watch(authenticatedDioProvider)
          .get<Map<String, dynamic>>('/spaces/$space/invitation');
      final data = response.data;
      if (data?['id'] == null) return null;
      return Invitation(
        data!['id'] as String,
        DateTime.tryParse(data['expires_at'] as String? ?? '')?.toLocal(),
      );
    }, retry: (_, _) => null);

class Space {
  const Space(this.id, this.memberCount, this.canInvite);

  final String id;
  final int memberCount;
  final bool canInvite;
}

class Invitation {
  const Invitation(this.id, this.expiresAt);

  final String id;
  final DateTime? expiresAt;
}
