/// Deep link carried by the invitation email:
/// `hadirmetrik://invitations/<token>`.
class InvitationLink {
  static const scheme = 'hadirmetrik';
  static const host = 'invitations';

  /// Backend token route constraint: `[A-Za-z0-9]{16,64}`.
  static final _token = RegExp(r'^[A-Za-z0-9]{16,64}$');

  static String? tokenFrom(Uri uri) {
    // 1. Direct query parameter ?token=...
    final queryToken = uri.queryParameters['token'];
    if (queryToken != null && _token.hasMatch(queryToken)) {
      return queryToken;
    }

    // 2. Hash fragment routing: /#/invitations/<token> or #token=<token>
    if (uri.hasFragment) {
      final frag = uri.fragment;
      if (frag.contains('invitations/')) {
        final candidate = frag.split('invitations/').last.split('?').first.split('/').first;
        if (_token.hasMatch(candidate)) return candidate;
      }
      if (frag.contains('token=')) {
        final candidate = frag.split('token=').last.split('&').first;
        if (_token.hasMatch(candidate)) return candidate;
      }
    }

    // 3. Web path segments: /invitations/<token>
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length >= 2 && segments[segments.length - 2] == 'invitations') {
      final candidate = segments.last;
      if (_token.hasMatch(candidate)) return candidate;
    }

    // 4. Custom mobile deep link scheme: hadirmetrik://invitations/<token>
    if (uri.scheme == scheme) {
      final String? candidate;
      if (uri.host == host && segments.length == 1) {
        candidate = segments.single;
      } else if (uri.host.isEmpty &&
          segments.length == 2 &&
          segments.first == host) {
        candidate = segments.last;
      } else {
        return null;
      }

      return _token.hasMatch(candidate) ? candidate : null;
    }

    return null;
  }
}

/// The token waits here while the employee logs in or replaces a temporary
/// password; the accept call happens only after a session exists.
class DeepLink {
  DeepLink._();

  static String? pendingToken;

  static bool get hasPending => pendingToken != null;

  static void remember(String token) => pendingToken = token;

  static String? take() {
    final token = pendingToken;
    pendingToken = null;
    return token;
  }
}
