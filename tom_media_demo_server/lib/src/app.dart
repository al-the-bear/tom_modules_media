// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Starting and stopping the server: `tom_core_server`'s configuration with
/// the `mediaDemo:` section, the storage endpoints under `/v1/storage`,
/// `/health`, and beside the router the model mirror (`/models/`) and the
/// demo's web build (`/`); no other endpoint of the framework is reachable.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http_client;
import 'package:shelf/shelf.dart';
import 'package:shelf_static/shelf_static.dart';
import 'package:tom_core_server/tom_core_server.dart';
import 'package:tom_core_storage/github.dart' show TomGitHubStorage;
import 'package:tom_core_storage/tom_core_storage.dart';

import 'catalogue.dart';
import 'mirror.dart';
import 'settings.dart';
import 'storage_api.dart';
import 'storage_service.dart';

/// The port the server listens on when nothing else is configured.
const int mediaDemoDefaultPort = 47920;

/// The server's configuration: `tom_core_server`'s keys (`port`, `host`,
/// `noSsl`, `certificateChain`, `privateKey`, `logLevel`, ...) from the
/// configuration file, the environment and the arguments, and the server's
/// own under `mediaDemo`. HTTPS by default: a browser keeps models and
/// opens the microphone only on a secure page.
@tomReflector
class MediaDemoServerConfiguration extends TomBaseServerConfiguration {
  MediaDemoServerConfiguration(super.args) {
    if (appId.isEmpty) appId = 'tom_media_demo_server';
    if (port == 0) port = mediaDemoDefaultPort;
    isolateLogging = false;
    isolateCount = 1;
  }

  /// The `mediaDemo:` section of the configuration file, as read.
  Map<String, dynamic> mediaDemo = {};

  /// The server's settings (`mediaDemo:`); a test may replace them.
  MediaDemoSettings settings = const MediaDemoSettings();

  @override
  void setValues(Map<String, dynamic> values) {
    tomReflectionInfo.setValues<MediaDemoServerConfiguration>(this, values);
    settings = MediaDemoSettings.fromMap(mediaDemo);
  }
}

/// A token source holding one token for `github.com`, read at start.
final class _StaticTokens implements TomTokenSource {
  const _StaticTokens(this.secret);

  final String secret;

  @override
  Future<TomToken?> tokenFor(String host) async =>
      host == 'github.com' ? TomToken(host: host, secret: secret) : null;
}

/// The handler for every request that is not the router's: the mirror,
/// then the web build; 404 for what neither serves.
Handler mediaDemoFrontHandler({
  required ModelMirror mirror,
  required String webRoot,
}) {
  final Handler? web = Directory(webRoot).existsSync()
      ? createStaticHandler(webRoot, defaultDocument: 'index.html')
      : null;
  return (Request request) async {
    final List<String> segments = request.url.pathSegments;
    if (segments.isNotEmpty && segments.first == 'models') {
      return mirror.handle(request);
    }
    if (web == null || (request.method != 'GET' && request.method != 'HEAD')) {
      return Response.notFound(null);
    }
    final Response response = await web(request);
    if (response.statusCode != HttpStatus.ok &&
        response.statusCode != HttpStatus.notModified) {
      return response;
    }
    // A page, not an API answer: the framework's `default-src 'none'`
    // would stop the application; it may not be framed all the same. Every
    // file is asked again after a deployment.
    return response.change(
      headers: {
        'Content-Security-Policy': "frame-ancestors 'none'",
        HttpHeaders.cacheControlHeader: 'no-cache',
      },
    );
  };
}

/// Whether [request] is for the router: `/health` or the storage
/// endpoints. Everything else is the web build's or the mirror's.
bool mediaDemoIsRouted(Request request) {
  final List<String> s = request.url.pathSegments;
  return (s.length == 1 && s.first == 'health') ||
      (s.length >= 2 && s[0] == 'v1' && s[1] == 'storage');
}

/// The middleware in front of the router: the storage endpoints and
/// `/health` go through the framework's authentication to the router;
/// every other request is answered by [front] alone, so none of the
/// framework's own endpoints (files, preferences, SCIM, sync, ...) is
/// reachable on this server.
Middleware mediaDemoGuard(Handler front) {
  final Middleware authentication = tomDefaultAuthenticationMiddleware(
    'tom_media_demo_server',
  );
  return (Handler inner) {
    final Handler routed = authentication(inner);
    return (Request request) =>
        mediaDemoIsRouted(request) ? routed(request) : front(request);
  };
}

/// A running server.
final class MediaDemoServerApp {
  MediaDemoServerApp._(this.server, this.http, this.mirror, this.storage);

  /// Starts the server with [configuration] (reflection initialised by the
  /// caller). [storage] replaces the GitHub backend (tests); [upstream]
  /// the mirror's HTTP client (tests).
  static Future<MediaDemoServerApp> start(
    MediaDemoServerConfiguration configuration, {
    TomStorage? storage,
    http_client.Client? upstream,
    void Function(String line)? log,
  }) async {
    final MediaDemoSettings s = configuration.settings;
    final void Function(String) say = log ?? tomLog.info;
    final TomStorage backend;
    if (storage != null) {
      backend = storage;
    } else {
      final String? token = s.token();
      if (token == null) {
        throw const MediaDemoSettingsException(
          'tokenFile',
          'no GitHub token: give mediaDemo.tokenFile or GITHUB_TOKEN',
        );
      }
      backend = TomGitHubStorage(tokens: _StaticTokens(token));
    }
    final DemoStorageApi api = DemoStorageApi(
      storage: backend,
      repository: s.repository,
      folder: s.folder,
    );
    final MirrorCatalogue catalogue = MirrorCatalogue.fromJson(
      File(s.catalogue).readAsStringSync(),
    );
    final ModelMirror mirror = ModelMirror(
      catalogue: catalogue,
      cacheDirectory: Directory(s.cacheDirectory),
      client: upstream,
    );
    TomBean.withType<MediaDemoStorageServer>(MediaDemoStorageServer(api));
    TomBean.withType<TomHealthServer>(TomHealthServer());
    TomResourceKeyProtection.globalSettingProtectionDefault = true;
    configuration.authenticationMiddleware = mediaDemoGuard(
      mediaDemoFrontHandler(mirror: mirror, webRoot: s.webRoot),
    );
    final TomServer server = TomServer(configuration);
    final HttpServer socket = await server.start();
    say(
      'media demo: listening on ${socket.address.address}:${socket.port} '
      '(${configuration.noSsl ? 'HTTP' : 'HTTPS'}), ${catalogue.files.length} '
      'model files, storage ${api.description}, web ${s.webRoot}',
    );
    if (s.prefetch) unawaited(mirror.prefetch(say));
    return MediaDemoServerApp._(server, socket, mirror, api);
  }

  final TomServer server;
  final HttpServer http;
  final ModelMirror mirror;
  final DemoStorageApi storage;

  int get port => http.port;

  Future<void> stop() async {
    mirror.close();
    await http.close(force: true);
  }
}

/// The environment of the server, the root of its one-level hierarchy.
const TomEnvironment mediaDemoEnvironment = TomEnvironment('prod');

/// Sets the platform and the runtime environment up (once per process,
/// after `initializeReflection()`), and installs the configuration file
/// [configFile] (null: none) as the server's configuration resources.
void mediaDemoInitialize({String? configFile}) {
  TomPlatformUtils.setCurrentPlatform(standalonePlatformUtils);
  TomRuntime.addEnvironment(mediaDemoEnvironment);
  TomRuntime.setRootEnvironment(mediaDemoEnvironment);
  TomRuntime.setCurrentEnvironment('prod', 'prod');
  TomRuntime.getCurrentEnvironment().initialize();
  TomRuntime.initializePlatform();
  final Map<String, dynamic> resources = <String, dynamic>{};
  if (configFile != null) {
    final File file = File(configFile);
    if (!file.existsSync()) {
      throw StateError(
        'media demo: the configuration file ${file.absolute.path} does not '
        'exist',
      );
    }
    mergeMapsOneSided(resources, TomYaml.loadYamlFile(configFile));
  }
  TomServerConfigResourceProvider.setServerConfigProvider(
    TomServerConfigResourceProvider.from(resources),
  );
}

/// The configuration file [args] name (`config=<path>`), else the
/// environment's `MEDIA_DEMO_CONFIG`, else `server.yaml` when it exists.
String? mediaDemoConfigFile(List<String> args) {
  for (final String a in args) {
    if (a.startsWith('config=')) return a.substring('config='.length);
  }
  final String? env = Platform.environment['MEDIA_DEMO_CONFIG'];
  if (env != null && env.isNotEmpty) return env;
  return File('server.yaml').existsSync() ? 'server.yaml' : null;
}

/// The address a health check asks: `/health` on [configuration]'s port
/// and host (the loopback when it listens on every address).
Uri mediaDemoHealthUrl(MediaDemoServerConfiguration configuration) {
  final String host = configuration.host;
  final bool any =
      host.isEmpty ||
      host == '0.0.0.0' ||
      host == '::' ||
      configuration.listenToAnyIp == true;
  return Uri(
    scheme: configuration.noSsl ? 'http' : 'https',
    host: any ? '127.0.0.1' : host,
    port: configuration.port,
    path: '/health',
  );
}

/// The container's health check: asks [url] and answers 0 when it says 200
/// within [timeout], else 1, saying why on [err]. The server's own
/// certificate is accepted whatever it is: the check asks this machine's
/// own server, whose certificate may be self-signed.
Future<int> mediaDemoHealthCheck(
  Uri url, {
  Duration timeout = const Duration(seconds: 5),
  StringSink? err,
}) async {
  final HttpClient client = HttpClient()
    ..connectionTimeout = timeout
    ..badCertificateCallback = (X509Certificate cert, String host, int port) =>
        host == url.host;
  try {
    final HttpClientRequest request = await client.getUrl(url).timeout(timeout);
    final HttpClientResponse response = await request.close().timeout(timeout);
    await response.drain<void>();
    if (response.statusCode == HttpStatus.ok) return 0;
    err?.writeln('media demo health: $url answered ${response.statusCode}');
    return 1;
  } on Object catch (e) {
    err?.writeln('media demo health: $url: $e');
    return 1;
  } finally {
    client.close(force: true);
  }
}

/// [value] as a JSON answer.
Response mediaDemoJson(Object value, {int status = 200}) => Response(
  status,
  body: jsonEncode(value),
  headers: {'content-type': 'application/json'},
);
