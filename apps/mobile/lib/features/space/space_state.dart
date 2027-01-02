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
  return id == null ? null : Space(id);
}, retry: (_, _) => null);

typedef Member = ({String id, String name, bool isMe});

/// The two people in a Space.
final membersProvider = FutureProvider.autoDispose.family<List<Member>, String>(
  (ref, space) async {
    // The name changes when the partner's account is erased.
    ref.watch(
      pairingProvider.select((pair) => pair.value?['partner_erased'] == true),
    );
    final response = await ref
        .watch(authenticatedDioProvider)
        .get<List<dynamic>>('/spaces/$space/members');
    return [
      for (final member in response.data!.cast<Map<String, dynamic>>())
        (
          id: member['user_id'] as String,
          name: member['display_name'] as String,
          isMe: member['is_me'] as bool,
        ),
    ];
  },
  retry: (_, _) => null,
);

/// Both people in one line, the signed-in person first.
String memberNames(List<Member> members) => [
  'You',
  for (final member in members)
    if (!member.isMe) member.name,
].join(' and ');

class Space {
  const Space(this.id);

  final String id;
}
