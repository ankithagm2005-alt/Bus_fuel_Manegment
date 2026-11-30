import 'dart:convert';
import 'package:shelf/shelf.dart';

Response jsonResponse(dynamic data, {int statusCode = 200}) {
  return Response(
    statusCode,
    body: jsonEncode(data),
    headers: {
      'content-type': 'application/json; charset=utf-8',
    },
  );
}

Response errorResponse(String message, {int statusCode = 400}) {
  return Response(
    statusCode,
    body: jsonEncode({'error': message}),
    headers: {
      'content-type': 'application/json; charset=utf-8',
    },
  );
}
