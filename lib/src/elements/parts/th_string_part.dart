// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'dart:convert';

import 'package:mapiah/src/constants/mp_constants.dart';
import 'package:mapiah/src/elements/parts/th_part.dart';

class THStringPart extends THPart {
  final String content;

  THStringPart({this.content = ''});

  @override
  THPartType get type => THPartType.string;

  static final _quoteRegex = RegExp(mpDoubleQuote);

  /// What Therion wouldn't read as one word without quotes: whitespace and
  /// quotes anywhere, a bracket or a comment at the start, and a backslash,
  /// which continues the line when it is the last character.
  static final RegExp _needsQuotesRegExp = RegExp(r'^[\[#]|[\s"\\]');

  @override
  Map<String, dynamic> toMap() {
    return {'partType': type.name, 'content': content};
  }

  factory THStringPart.fromMap(Map<String, dynamic> map) {
    return THStringPart(content: map['content'] ?? '');
  }

  factory THStringPart.fromJson(String jsonString) {
    return THStringPart.fromMap(jsonDecode(jsonString));
  }

  @override
  THStringPart copyWith({String? content}) {
    return THStringPart(content: content ?? this.content);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is THStringPart && other.content == content;
  }

  @override
  int get hashCode => content.hashCode;

  @override
  String toString() {
    String asString = content;

    if (content.isEmpty) {
      asString = r'""';
    } else if (content.contains(_needsQuotesRegExp)) {
      asString = asString.replaceAll(_quoteRegex, mpDoubleQuotePair);
      asString = '"$asString"';
    }

    return asString;
  }
}
