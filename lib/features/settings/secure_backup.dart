import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'backup_service.dart';

const _magic = 'HAKOENC1';
const _size = 256 * 1024;
Future<bool> encryptedBackup(File file) async {
  final f = await file.open();
  try {
    return String.fromCharCodes(await f.read(8)) == _magic;
  } finally {
    await f.close();
  }
}

// Each nonce binds a record to its stream position. An authenticated empty
// record is mandatory, including for inputs exactly divisible by _size.
Future<void> transformBackup(File source, File target, String password, {required bool decrypt}) =>
    Isolate.run(() async {
      final random = Random.secure();
      final aes = AesGcm.with256bits();
      final input = await source.open();
      const bad = BackupException('密码错误或加密备份损坏');
      try {
        final header = decrypt
            ? await input.read(32)
            : Uint8List.fromList([..._magic.codeUnits, for (int i = 0; i < 24; i++) random.nextInt(256)]);
        if (header.length != 32 || String.fromCharCodes(header.take(8)) != _magic) throw bad;
        final key = await Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: 210000,
          bits: 256,
        ).deriveKeyFromPassword(password: password, nonce: header.sublist(8, 24));
        final output = await target.open(mode: FileMode.write);
        try {
          if (!decrypt) await output.writeFrom(header);
          for (int i = 0; ; i++) {
            final counter = ByteData(4)..setUint32(0, i);
            final nonce = [...header.sublist(24), ...counter.buffer.asUint8List()];
            if (!decrypt) {
              final data = await input.read(_size);
              final box = await aes.encrypt(data, secretKey: key, nonce: nonce, aad: header);
              await output.writeFrom((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List());
              await output.writeFrom(box.cipherText);
              await output.writeFrom(box.mac.bytes);
              if (data.isEmpty) break;
            } else {
              final prefix = await input.read(4);
              if (prefix.length != 4) throw bad;
              final n = ByteData.sublistView(prefix).getUint32(0);
              if (n > _size) throw bad;
              final data = await input.read(n), tag = await input.read(16);
              if (data.length != n || tag.length != 16) throw bad;
              final plain = await aes.decrypt(
                SecretBox(data, nonce: nonce, mac: Mac(tag)),
                secretKey: key,
                aad: header,
              );
              if (n == 0) {
                if (await input.readByte() != -1) throw bad;
                break;
              }
              await output.writeFrom(plain);
            }
          }
        } finally {
          await output.close();
        }
      } on SecretBoxAuthenticationError {
        throw bad;
      } finally {
        await input.close();
      }
    });
