/// Central place for API configuration.
 
 
class ApiConfig {
  ApiConfig._();

  static const String baseUrl = 'https://emergency-grad.duckdns.org/api' ;
  //String.fromEnvironment(
  //  'API_BASE_URL',
  //  defaultValue: 'https://emergency-grad.duckdns.org/api',
  //);

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);
}
