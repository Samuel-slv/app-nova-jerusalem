import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Imagem pronta para enviar
class Imagem {
  final Uint8List bytes;
  final String extensao; // jpg | png | webp
  const Imagem(this.bytes, this.extensao);
  String get mime => extensao == 'jpg' ? 'image/jpeg' : 'image/$extensao';
}

const _limite = 2 * 1024 * 1024; // o mesmo do banco

/// Abre a galeria. Cada foto é diminuída e regravada no aparelho: fica leve e perde os dados escondidos
/// (como o local onde foi tirada). Devolve as que servem e quantas ficaram de fora.
Future<(List<Imagem>, int)> escolherImagens({bool varias = false, double lado = 1600}) async {
  final p = ImagePicker();
  final List<XFile> arquivos;
  if (varias) {
    arquivos = await p.pickMultiImage(maxWidth: lado, maxHeight: lado, imageQuality: 82);
  } else {
    final a = await p.pickImage(source: ImageSource.gallery, maxWidth: lado, maxHeight: lado, imageQuality: 82);
    arquivos = [if (a != null) a];
  }
  final ok = <Imagem>[];
  for (final a in arquivos) {
    final b = await a.readAsBytes();
    final ext = tipoDaImagem(b);
    if (ext != null && b.length <= _limite) ok.add(Imagem(b, ext));
  }
  return (ok, arquivos.length - ok.length);
}

/// Olha o começo do arquivo (não o nome) para saber se é mesmo uma imagem
String? tipoDaImagem(Uint8List b) {
  bool tem(int em, List<int> v) {
    if (b.length < em + v.length) return false;
    for (var i = 0; i < v.length; i++) {
      if (b[em + i] != v[i]) return false;
    }
    return true;
  }

  if (tem(0, [0xFF, 0xD8, 0xFF])) return 'jpg';
  if (tem(0, [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (tem(0, [0x52, 0x49, 0x46, 0x46]) && tem(8, [0x57, 0x45, 0x42, 0x50])) return 'webp';
  return null;
}
