import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class SpeechToTextException implements Exception {
  final String message;
  SpeechToTextException(this.message);
  @override
  String toString() => message;
}

Future<String> transcribeAudio(String filePath) async {
  final uri = Uri.parse('https://api.mybackend.com/transcribe'); 
  
  try {
    var request = http.MultipartRequest('POST', uri);
    request.files.add(await http.MultipartFile.fromPath('audio_file', filePath));

    var streamedResponse = await request.send().timeout(const Duration(seconds: 5));
    var response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      final responseData = json.decode(response.body);
      return responseData['transcript'] ?? '';
    } else {
      throw SpeechToTextException('Lỗi Server: Mã ${response.statusCode}');
    }
  } on TimeoutException {
    throw SpeechToTextException('Timeout');
  } on SocketException {
    throw SpeechToTextException('NetworkError');
  } catch (e) {
    throw SpeechToTextException('UnknownError');
  }
}