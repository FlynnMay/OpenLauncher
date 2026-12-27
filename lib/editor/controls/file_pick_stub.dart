class PickedFile {
  String get name => throw UnsupportedError('No files outside a browser');

  Future<({int status, String body})> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
  }) => throw UnsupportedError('No files outside a browser');
}

Future<PickedFile?> pickFile({required String accept}) =>
    throw UnsupportedError('No files outside a browser');
