import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_static/shelf_static.dart';

/// Pure Dart static web server + /api reverse proxy on Port 3000
/// Serves the compiled Flutter Web app (`../flutter_web/build/web`)
/// and forwards `/api/*` requests to the Dart Shelf backend (`127.0.0.1:5000`).
void main(List<String> args) async {
  final baseDir = Directory.current.path;
  final webDir = Directory('$baseDir/../flutter_web/build/web');
  if (!webDir.existsSync()) {
    stderr.writeln('[Dart Web Server] ERROR: Flutter Web build not found at ${webDir.path}');
    stderr.writeln('Run: cd ../flutter_web && flutter build web --release');
    exit(1);
  }

  final staticHandler = createStaticHandler(
    webDir.path,
    defaultDocument: 'index.html',
  );

  final httpClient = HttpClient();

  Future<Response> proxyApi(Request request) async {
    final targetUri = Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: 5000,
      path: request.requestedUri.path,
      query: request.requestedUri.hasQuery ? request.requestedUri.query : null,
    );

    final upstreamReq = await httpClient.openUrl(request.method, targetUri);
    request.headers.forEach((name, value) {
      final lower = name.toLowerCase();
      if (lower != 'host' && lower != 'content-length') {
        upstreamReq.headers.set(name, value);
      }
    });

    await for (final chunk in request.read()) {
      upstreamReq.add(chunk);
    }

    final upstreamRes = await upstreamReq.close();
    final resHeaders = <String, Object>{};
    upstreamRes.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower != 'transfer-encoding') {
        resHeaders[name] = values.length == 1 ? values.first : values;
      }
    });

    return Response(
      upstreamRes.statusCode,
      body: upstreamRes,
      headers: resHeaders,
    );
  }

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware((inner) => (Request req) async {
            final res = await inner(req);
            if (req.url.path == 'api' || req.url.path.startsWith('api/')) {
              return res;
            }
            return res.change(headers: {
              'cache-control': 'no-store, no-cache, must-revalidate, max-age=0',
              'pragma': 'no-cache',
            });
          })
      .addHandler((Request request) async {
    if (request.url.path == 'api' || request.url.path.startsWith('api/')) {
      try {
        return await proxyApi(request);
      } catch (e) {
        return Response(
          503,
          body: '{"error":"Backend API server is offline (port 5000). Start dart_backend first."}',
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
    }

    final res = await staticHandler(request);
    if (res.statusCode != 404) return res;

    // SPA fallback to index.html
    final indexFile = File('${webDir.path}/index.html');
    return Response.ok(
      indexFile.openRead(),
      headers: {'content-type': 'text/html; charset=utf-8'},
    );
  });

  final port = args.isNotEmpty ? (int.tryParse(args[0]) ?? 3000) : 3000;
  final server = await io.serve(handler, InternetAddress.anyIPv4, port);
  print('[Dart Web Server] Flutter Web portal serving on http://localhost:${server.port} (API proxied to 127.0.0.1:5000)');

  ProcessSignal.sigint.watch().listen((_) async {
    await server.close(force: true);
    httpClient.close(force: true);
    exit(0);
  });
}
