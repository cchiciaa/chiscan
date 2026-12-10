class ApiConfig {
  ApiConfig._();

  static const String configuredBaseUrl =
      String.fromEnvironment('API_BASE_URL');
  static const bool useApi = configuredBaseUrl != '';
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000/api',
  );
  static const Duration requestTimeout = Duration(seconds: 15);
}
