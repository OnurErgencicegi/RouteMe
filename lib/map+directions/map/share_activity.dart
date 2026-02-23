import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';


class ShareActivityScreen extends StatefulWidget {
  final int coordId;

  const ShareActivityScreen({Key? key, required this.coordId})
      : super(key: key);

  @override
  State<ShareActivityScreen> createState() => _ShareActivityScreenState();
}

final apiProvider = ApiProvider();

class _ShareActivityScreenState extends State<ShareActivityScreen> {
  final TextEditingController _descriptionController = TextEditingController();
  File? _imageFile;
  bool _isSubmitting = false;

  Future<void> _pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(source: source);
    if (picked != null) {
      setState(() {
        _imageFile = File(picked.path);
      });
    }
  }

  Future<void> _submitActivity() async {
    final caption = _descriptionController.text.trim();

    if (caption.isEmpty && _imageFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lütfen açıklama yazın veya fotoğraf ekleyin'),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await apiProvider.markVisited(
        coordId: widget.coordId,
        postCaption: caption.isNotEmpty ? caption : null,
        postImage: _imageFile,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Paylaşım başarıyla gönderildi')),
      );
      Navigator.pop(context);
    } catch (e) {
      debugPrint("🛑 Exception: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bir hata oluştu')),
      );
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bir Aktivite Paylaş')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'What do you feel about this place?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            _imageFile != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(_imageFile!, height: 200),
                  )
                : const SizedBox(
                    height: 200,
                    child: Center(child: Text("Fotoğraf seçilmedi")),
                  ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('Fotoğraf Çek'),
                ),
                ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Galeriden Seç'),
                ),
              ],
            ),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _submitActivity,
              icon: const Icon(Icons.send),
              label: Text(_isSubmitting ? 'Gönderiliyor...' : 'Paylaş'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
                textStyle: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
