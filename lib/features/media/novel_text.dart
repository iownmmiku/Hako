import 'dart:convert';
import 'dart:typed_data';

/// 把小说文件或页面按编码还原成文字：带 BOM 的 UTF-16、UTF-8，都不行再按 GBK（GB18030 的常用区）。
///
/// 晋江等站点的页面是 GB18030，导入的 TXT 也常见 GBK，所以两边共用这一份实现。
/// [lenient] 为 true 时遇到码表里没有的字节写成 U+FFFD 继续读（网页偶有 GB18030 四字节区，
/// 不应该因此整章读不出来）；为 false 时直接抛 [FormatException]（导入文件时宁可报错）。
String decodeNovel(Uint8List bytes, ByteData gbk, {bool lenient = false}) {
  if (bytes.length >= 2 && ((bytes[0] == 255 && bytes[1] == 254) || (bytes[0] == 254 && bytes[1] == 255))) {
    if (bytes.length.isOdd) throw const FormatException();
    final data = ByteData.sublistView(bytes);
    return String.fromCharCodes([
      for (int i = 2; i < bytes.length; i += 2) data.getUint16(i, bytes[0] == 255 ? Endian.little : Endian.big),
    ]);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    final result = StringBuffer();
    void broken() {
      if (!lenient) throw const FormatException();
      result.write('\uFFFD');
    }

    for (int i = 0; i < bytes.length; i++) {
      final a = bytes[i];
      if (a < 128) {
        result.writeCharCode(a);
        continue;
      }
      if (a == 128) {
        result.write('€');
        continue;
      }
      if (a > 254 || i + 1 >= bytes.length) {
        broken();
        continue;
      }
      final b = bytes[i + 1];
      // GB18030 四字节区（第二字节是 0x30–0x39）码表里没有：整个字记一个替换符，
      // 不能只跳过首字节，否则后面的数字字节会被当成正文里的「0」「5」。
      if (b >= 0x30 && b <= 0x39 && i + 3 < bytes.length) {
        final c = bytes[i + 2], d = bytes[i + 3];
        if (c >= 0x81 && c <= 0xFE && d >= 0x30 && d <= 0x39) {
          broken();
          i += 3;
          continue;
        }
      }
      final trail = b >= 64 && b <= 254 && b != 127;
      final code = trail ? gbk.getUint16(((a - 129) * 191 + b - 64) * 2, Endian.little) : 0;
      if (code == 0) {
        broken();
        // 合法的双字节组合只是码表里没有：两个字节一起跳过，免得后面错位；
        // 第二字节本身不合法（比如是 ASCII）时只跳首字节，让它按单字节重读。
        if (trail) i++;
        continue;
      }
      result.writeCharCode(code);
      i++;
    }
    return result.toString();
  }
}
