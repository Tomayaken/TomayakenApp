class ApiConfig {
  const ApiConfig({String? baseUrl})
    : _baseUrl = baseUrl ?? const String.fromEnvironment('API_BASE_URL');

  final String _baseUrl;

  Uri endpoint(String path, {Map<String, String> queryParameters = const {}}) {
    final baseUri = Uri.tryParse(_baseUrl);
    if (baseUri == null ||
        !baseUri.hasAuthority ||
        (baseUri.scheme != 'https' && baseUri.scheme != 'http')) {
      throw const ApiConfigurationException();
    }

    var basePath = baseUri.path.replaceAll(RegExp(r'/+$'), '');
    basePath = basePath.replaceFirst(RegExp(r'(?:/api/v1)+$'), '/api/v1');
    final apiPath = basePath.endsWith('/api/v1')
        ? basePath
        : '$basePath/api/v1';

    var endpointPath = path.replaceFirst(RegExp(r'^/+'), '');
    if (endpointPath == 'api/v1') {
      endpointPath = '';
    } else if (endpointPath.startsWith('api/v1/')) {
      endpointPath = endpointPath.substring('api/v1/'.length);
    }

    final normalizedPath = endpointPath.isEmpty
        ? apiPath
        : '$apiPath/$endpointPath';
    return Uri(
      scheme: baseUri.scheme,
      userInfo: baseUri.userInfo.isEmpty ? null : baseUri.userInfo,
      host: baseUri.host,
      port: baseUri.hasPort ? baseUri.port : null,
      path: normalizedPath,
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
  }
}

class ApiConfigurationException implements Exception {
  const ApiConfigurationException();

  @override
  String toString() => 'API接続先が設定されていません。API_BASE_URLを確認してください。';
}
