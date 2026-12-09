/// The demo's GitHub token: kept in the platform's secret store (Keychain,
/// the Android Keystore, the desktop's credential store), never in a file.
library;

import 'dart:convert';

import 'package:tom_core_storage/settings.dart' show TomSecretStore;
import 'package:tom_core_storage/tom_core_storage.dart'
    show TomToken, TomTokenListing, TomTokenSource;
import 'package:tom_credentials_ui/tom_credentials_ui.dart' show TomTokenKeeper;

/// The tokens the demo holds, by host: what [TomGitHubStorage] reads on
/// every request, and what the token dialog stores into.
///
/// No operation answers a secret to a screen: [listTokens] gives hosts and
/// accounts only.
final class DemoTokens implements TomTokenSource, TomTokenKeeper {
  DemoTokens(this.store);

  final TomSecretStore store;

  /// The hosts the demo talks to.
  static const List<String> hosts = ['github.com'];

  static String _handle(String host) => 'token.$host';

  @override
  Future<TomToken?> tokenFor(String host) async {
    final String? kept = await store.read(_handle(host));
    if (kept == null) return null;
    final Map<String, Object?> json =
        (jsonDecode(kept) as Map<Object?, Object?>).cast();
    return TomToken(
      host: host,
      secret: json['secret']! as String,
      account: json['account'] as String?,
    );
  }

  @override
  bool get keepsBeyondSession => true;

  @override
  Future<List<TomTokenListing>> listTokens() async => [
    for (final String host in hosts)
      if (await tokenFor(host) case final TomToken t)
        TomTokenListing(host: t.host, account: t.account),
  ];

  @override
  Future<bool> storeToken(TomToken token) async {
    await store.write(
      _handle(token.host),
      jsonEncode({'secret': token.secret, 'account': ?token.account}),
    );
    return true;
  }

  @override
  Future<bool> revokeToken(String host) async {
    await store.delete(_handle(host));
    return true;
  }
}
