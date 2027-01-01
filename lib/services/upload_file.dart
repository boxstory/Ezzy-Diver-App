import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

/// A file for a multipart upload, labelled with its image type.
///
/// `http` labels every file `application/octet-stream` unless told otherwise, and
/// the backend refuses a profile photo that is not labelled as an image. Any other
/// kind of file keeps the default label.
Future<http.MultipartFile> uploadFile(String field, String path) =>
    http.MultipartFile.fromPath(field, path, contentType: _imageType(path));

MediaType? _imageType(String path) => switch (path.split('.').last.toLowerCase()) {
      'jpg' || 'jpeg' => MediaType('image', 'jpeg'),
      'png' => MediaType('image', 'png'),
      'webp' => MediaType('image', 'webp'),
      _ => null,
    };
