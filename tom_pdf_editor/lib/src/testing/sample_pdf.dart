// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:convert';
import 'dart:typed_data';

/// A small, valid PDF made here (no file to ship, nothing of anyone
/// else's): [pages] A4 pages, each showing `<text> <n>` in Helvetica, with a
/// correct cross-reference table. For tests and examples that need a real
/// document on any platform — an in-memory file system on a phone or in a
/// browser.
Uint8List buildSamplePdf({String text = 'Tom sample page', int pages = 2}) {
  if (pages < 1) throw ArgumentError.value(pages, 'pages', 'at least 1');
  final objects = <String>[];
  // 1 catalog, 2 pages, 3 font, then per page: the page and its content.
  final kids = [for (var i = 0; i < pages; i++) '${4 + 2 * i} 0 R'];
  objects
    ..add('<< /Type /Catalog /Pages 2 0 R >>')
    ..add('<< /Type /Pages /Kids [${kids.join(' ')}] /Count $pages >>')
    ..add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
  for (var i = 0; i < pages; i++) {
    final escaped = '$text ${i + 1}'
        .replaceAll(r'\', r'\\')
        .replaceAll('(', r'\(')
        .replaceAll(')', r'\)');
    final stream = 'BT /F1 24 Tf 72 760 Td ($escaped) Tj ET';
    objects
      ..add(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 3 0 R >> >> /Contents ${5 + 2 * i} 0 R >>',
      )
      ..add('<< /Length ${stream.length} >>\nstream\n$stream\nendstream');
  }
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = out.length;
  out
    ..write('xref\n0 ${objects.length + 1}\n')
    ..write('0000000000 65535 f \n');
  for (final offset in offsets) {
    out.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  out
    ..write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n')
    ..write('startxref\n$xref\n%%EOF\n');
  // Every character is ASCII: the string's length is the byte offset.
  return Uint8List.fromList(ascii.encode(out.toString()));
}
