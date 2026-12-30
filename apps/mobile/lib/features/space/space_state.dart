import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinus_mobile/core/auth/auth_controller.dart';
import 'package:pinus_mobile/core/auth/auth_state.dart';
import 'package:pinus_mobile/core/network/dio_provider.dart';

final signedInProvider = Provider<bool>((ref) {
  final state = ref.watch(authenticationControllerProvider);
  return state is Authenticated || state is AuthenticationRefreshFailure;
});

final pairingProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async {
  if (!ref.watch(signedInProvider)) return {};
  return (await ref
          .watch(authenticatedDioProvider)
          .get<Map<String, dynamic>>('/pairing/current'))
      .data!;
}, retry: (_, _) => null);

/// The name shown for the signed-in person.
final displayNameProvider = FutureProvider.autoDispose<String?>((ref) async {
  if (!ref.watch(signedInProvider)) return null;
  final profile = await ref
      .watch(authenticatedDioProvider)
      .get<Map<String, dynamic>>('/me');
  return profile.data?['display_name'] as String?;
}, retry: (_, _) => null);

final spaceProvider = FutureProvider.autoDispose<Space?>((ref) async {
  final pairing = await ref.watch(pairingProvider.future);
  final id = pairing['space_id'] as String?;
  return id == null ? null : Space(id, 2, false);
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
