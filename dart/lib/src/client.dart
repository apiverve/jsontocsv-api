import 'dart:convert';
import 'package:http/http.dart' as http;
import 'models.dart';

/// Validation rule for a parameter.
class ValidationRule {
  final String type;
  final bool required;
  final num? min;
  final num? max;
  final int? minLength;
  final int? maxLength;
  final String? format;
  final List<String>? enumValues;

  const ValidationRule({
    required this.type,
    required this.required,
    this.min,
    this.max,
    this.minLength,
    this.maxLength,
    this.format,
    this.enumValues,
  });
}

/// Exception thrown when parameter validation fails.
class JsontocsvValidationException implements Exception {
  final List<String> errors;

  JsontocsvValidationException(this.errors);

  @override
  String toString() => 'JsontocsvValidationException: ${errors.join("; ")}';
}

/// Format validation patterns.
final _formatPatterns = {
  'email': RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$'),
  'url': RegExp(r'^https?://.+'),
  'ip': RegExp(r'^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$|^([0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}$'),
  'date': RegExp(r'^\d{4}-\d{2}-\d{2}$'),
  'hexColor': RegExp(r'^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$'),
};

/// JSON to CSV Converter API client.
///
/// For more information, visit: https://apiverve.com/marketplace/jsontocsv?utm_source=dart&utm_medium=referral&utm_content=readme
///
/// Parameters:
/// * [json] (required) - The JSON array to convert to CSV (must be array of objects)
/// * [delimiter] - The delimiter to use in the CSV
/// * [includeHeader] - Whether to include column headers in the output (default: true)
/// * [flatten] - Flatten nested objects into dot-path columns such as customer.address.city instead of writing them as JSON in one cell (default: false)
class JsontocsvClient {
  final String apiKey;
  final String baseUrl;
  final http.Client _httpClient;

  /// Validation rules for parameters.
  static final Map<String, ValidationRule> _validationRules = <String, ValidationRule>{
    'json': ValidationRule(type: 'array', required: true),
    'delimiter': ValidationRule(type: 'string', required: false),
    'include_header': ValidationRule(type: 'boolean', required: false),
    'flatten': ValidationRule(type: 'boolean', required: false),
  };

  JsontocsvClient(this.apiKey, {
    this.baseUrl = 'https://api.apiverve.com/v1/jsontocsv',
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  /// Validates parameters against defined rules.
  /// Throws [JsontocsvValidationException] if validation fails.
  void _validateParams(Map<String, dynamic> params) {
    final errors = <String>[];

    for (final entry in _validationRules.entries) {
      final paramName = entry.key;
      final rule = entry.value;
      final value = params[paramName];

      // Check required
      if (rule.required && (value == null || (value is String && value.isEmpty))) {
        errors.add('Required parameter [$paramName] is missing');
        continue;
      }

      if (value == null) continue;

      // Type-specific validation
      if (rule.type == 'integer' || rule.type == 'number') {
        final numValue = value is num ? value : num.tryParse(value.toString());
        if (numValue == null) {
          errors.add('Parameter [$paramName] must be a valid ${rule.type}');
          continue;
        }
        if (rule.min != null && numValue < rule.min!) {
          errors.add('Parameter [$paramName] must be at least ${rule.min}');
        }
        if (rule.max != null && numValue > rule.max!) {
          errors.add('Parameter [$paramName] must be at most ${rule.max}');
        }
      } else if (rule.type == 'string' && value is String) {
        if (rule.minLength != null && value.length < rule.minLength!) {
          errors.add('Parameter [$paramName] must be at least ${rule.minLength} characters');
        }
        if (rule.maxLength != null && value.length > rule.maxLength!) {
          errors.add('Parameter [$paramName] must be at most ${rule.maxLength} characters');
        }
        if (rule.format != null && _formatPatterns.containsKey(rule.format)) {
          if (!_formatPatterns[rule.format]!.hasMatch(value)) {
            errors.add('Parameter [$paramName] must be a valid ${rule.format}');
          }
        }
      }

      // Enum validation
      if (rule.enumValues != null && rule.enumValues!.isNotEmpty) {
        if (!rule.enumValues!.contains(value.toString())) {
          errors.add('Parameter [$paramName] must be one of: ${rule.enumValues!.join(", ")}');
        }
      }
    }

    if (errors.isNotEmpty) {
      throw JsontocsvValidationException(errors);
    }
  }

  /// Execute a request to the JSON to CSV Converter API.
  ///
  /// Parameters are validated before sending the request.
  Future<JsontocsvResponse> execute(Map<String, dynamic> params) async {
    // Validate parameters
    _validateParams(params);
    if (apiKey.isEmpty) {
      throw JsontocsvException('API key is required. Get your API key at: https://apiverve.com');
    }

    try {
      final response = await _httpClient.post(
        Uri.parse(baseUrl),
        headers: {
          'x-api-key': apiKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode(params),
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return JsontocsvResponse.fromJson(json);
      } else if (response.statusCode == 401) {
        throw JsontocsvException('Invalid API key');
      } else if (response.statusCode == 404) {
        throw JsontocsvException('Resource not found');
      } else {
        throw JsontocsvException('API error: ${response.statusCode}');
      }
    } catch (e) {
      if (e is JsontocsvException) rethrow;
      throw JsontocsvException('Request failed: $e');
    }
  }


  /// Close the HTTP client.
  void close() {
    _httpClient.close();
  }
}

/// Exception thrown by the JSON to CSV Converter API client.
class JsontocsvException implements Exception {
  final String message;

  JsontocsvException(this.message);

  @override
  String toString() => 'JsontocsvException: $message';
}
