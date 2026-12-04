import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

Future<String> readLabelText(String path, List<int> bytes) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  final temp = File(
    '${(await getTemporaryDirectory()).path}/invora-label-${DateTime.now().microsecondsSinceEpoch}.jpg',
  );
  try {
    await temp.writeAsBytes(bytes, flush: true);
    return (await recognizer.processImage(InputImage.fromFilePath(temp.path)))
        .text;
  } finally {
    await recognizer.close();
    if (await temp.exists()) await temp.delete();
  }
}
