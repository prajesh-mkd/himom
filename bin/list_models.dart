import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  // Load .env manually
  final envFile = File('.env');
  String apiKey = '';
  if (await envFile.exists()) {
    final lines = await envFile.readAsLines();
    for (final line in lines) {
      if (line.startsWith('GEMINI_API_KEY=')) {
        apiKey = line.split('=')[1].trim();
        break;
      }
    }
  }

  if (apiKey.isEmpty) {
    print('GEMINI_API_KEY not found in .env');
    // Try to get from args if provided
    if (Platform.environment.containsKey('GEMINI_API_KEY')) {
       apiKey = Platform.environment['GEMINI_API_KEY']!;
    } else {
       print('Please provide GEMINI_API_KEY in .env');
       return; 
    }
  }

  print('Using API Key: ${apiKey.substring(0, 5)}...');

  await listModels(apiKey);
}

Future<void> listModels(String apiKey) async {
  final client = HttpClient();
  try {
    final uri = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey');
    final request = await client.getUrl(uri);
    final response = await request.close();
    
    final responseBody = await response.transform(utf8.decoder).join();
    
    if (response.statusCode == 200) {
      final json = jsonDecode(responseBody);
      final models = json['models'] as List;
      print('\nAvailable Models:');
      for (final m in models) {
        final name = m['name'];
        final display = m['displayName'];
        final methods = m['supportedGenerationMethods'] as List;
        
        if (methods.contains('generateContent')) {
           print(' - $name ($display) [Content Generation Supported]');
        } else {
           print(' - $name ($display)');
        }
      }
    } else {
      print('Failed: ${response.statusCode} $responseBody');
    }
  } catch (e) {
    print('Error listing models: $e');
  } finally {
    client.close();
  }
}
