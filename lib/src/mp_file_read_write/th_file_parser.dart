// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2023- Mapiah Ltda
import 'package:mapiah/src/auxiliary/mp_directory_aux.dart';
import 'package:mapiah/src/auxiliary/mp_file_system.dart';
import 'package:mapiah/src/auxiliary/mp_locator.dart';
import 'package:mapiah/src/elements/th_data/th_centreline.dart';
import 'package:mapiah/src/elements/th_data/th_data_comment.dart';
import 'package:mapiah/src/elements/th_data/th_data_element.dart';
import 'package:mapiah/src/elements/th_data/th_data_file.dart';
import 'package:mapiah/src/elements/th_data/th_data_general.dart';
import 'package:mapiah/src/elements/th_data/th_data_input.dart';
import 'package:mapiah/src/elements/th_data/th_equate.dart';
import 'package:mapiah/src/elements/th_data/th_import.dart';
import 'package:mapiah/src/elements/th_data/th_inline_scrap.dart';
import 'package:mapiah/src/elements/th_data/th_join.dart';
import 'package:mapiah/src/elements/th_data/th_join_item.dart';
import 'package:mapiah/src/elements/th_data/th_map.dart';
import 'package:mapiah/src/elements/th_data/th_surface.dart';
import 'package:mapiah/src/elements/th_data/th_survey.dart';
import 'package:mapiah/src/elements/th_file_parse_error.dart';
import 'package:mapiah/src/mp_file_read_write/grammar_utils.dart';
import 'package:mapiah/src/mp_file_read_write/th_grammar.dart';
import 'package:petitparser/petitparser.dart';

/// A line of the file, or several joined with trailing backslashes, as written.
typedef _SourceText = ({int firstLineNumber, int lastLineNumber, String text});

/// A command inside a block: joined into one line, and as written.
typedef _BlockCommand = ({String line, String text});

/// The lines from a block's first command to the one that closes it.
typedef _Block = ({
  int firstLineNumber,
  int firstDataLineNumber,

  /// 0 when no line closes the block.
  int endLineNumber,
  int nextLineIndex,
  String text,
  List<String> rawLines,
  List<_BlockCommand> commands,
});

typedef _BlockStart = ({
  RegExp endCommand,
  THDataElement Function(_Block block) build,
});

/// Parser for Therion survey data (`.th`) files.
class THFileParser {
  final THGrammar _grammar = THGrammar();

  /// A line of a `map ... endmap` block: its words as written, without the
  /// surrounding whitespace and the trailing comment.
  static final Parser _mapItemArgumentsParser =
      (GrammarUtils.thWhitespaceOptional() & GrammarUtils.rawArguments()).pick(
        1,
      );

  late final Parser _statementParser;

  /// The survey option that says whether the survey makes a namespace.
  static const String _namespaceOption = '-namespace';

  /// The value of an on/off option that turns it off.
  static const String _offValue = 'off';

  static const String _surveyStartType = 'surveyStart';
  static const String _surveyEndType = 'surveyEnd';
  static const String _settingType = 'setting';
  static const String _generalType = 'general';
  static const String _encodingCommand = 'encoding';

  static const String _spaceAndIDRegExp =
      '${GrammarUtils.whitespaceRegExpClass}+'
      '(${GrammarUtils.nonWhitespaceRegExpClass}+)';

  static final RegExp _centrelineStart = GrammarUtils.commandRegExp(
    'cent(?:re|er)line',
  );
  static final RegExp _centrelineEnd = GrammarUtils.commandRegExp(
    'endcent(?:re|er)line',
  );
  static final RegExp _mapStart = GrammarUtils.commandRegExp(
    'map',
    _spaceAndIDRegExp,
  );
  static final RegExp _mapEnd = GrammarUtils.commandRegExp('endmap');
  static final RegExp _scrapStart = GrammarUtils.commandRegExp(
    'scrap',
    _spaceAndIDRegExp,
  );
  static final RegExp _scrapEnd = GrammarUtils.commandRegExp('endscrap');
  static final RegExp _surfaceStart = GrammarUtils.commandRegExp('surface');
  static final RegExp _surfaceEnd = GrammarUtils.commandRegExp('endsurface');

  /// The file system [parseFile] reads from: the one given to the
  /// constructor, or `MPLocator().mpFileSystem`.
  final MPFileSystem? _fileSystemOverride;

  MPFileSystem get _fileSystem =>
      _fileSystemOverride ?? MPLocator().mpFileSystem;

  /// [fileSystem] defaults to `MPLocator().mpFileSystem`.
  THFileParser({MPFileSystem? fileSystem}) : _fileSystemOverride = fileSystem {
    _statementParser = _grammar.buildFrom(_grammar.thDataStatement());
  }

  /// Parses a .th file from the given file path.
  Future<THDataFile> parseFile(String filePath) async {
    final MPFileSystem fileSystem = _fileSystem;

    if (!await fileSystem.fileExists(filePath)) {
      return THDataFile(
        filename: filePath,
        parseErrors: <THFileParseError>[
          THFileParseError(
            kind: THFileParseErrorKind.fileNotFound,
            lineNumber: 0,
            detail: filePath,
          ),
        ],
      );
    }

    final String content = await fileSystem.readAsString(filePath);

    return parseString(content, filename: filePath);
  }

  /// The line starting at [lineIndex] of [lines], joined with the next ones
  /// while it ends in a backslash, as Therion's `read_line` does.
  static String _readContinuedLine(List<String> lines, int lineIndex) {
    String line = lines[lineIndex];

    while (GrammarUtils.isContinuedLine(line) &&
        ((lineIndex + 1) < lines.length)) {
      lineIndex++;
      line = GrammarUtils.joinContinuedLine(line, lines[lineIndex]);
    }

    return line;
  }

  /// The index of the last physical line of the line [_readContinuedLine]
  /// reads from [lineIndex].
  static int _continuedLineEnd(List<String> lines, int lineIndex) {
    while (GrammarUtils.isContinuedLine(lines[lineIndex]) &&
        ((lineIndex + 1) < lines.length)) {
      lineIndex++;
    }

    return lineIndex;
  }

  /// Whether a survey with the options [rawOptions] makes a namespace: it
  /// does unless they say `-namespace off`.
  static bool _createsNamespace(String rawOptions) {
    final List<String> words = GrammarUtils.splitArguments(rawOptions);

    for (int index = 0; index < (words.length - 1); index++) {
      final bool isNamespaceOption =
          words[index].toLowerCase() == _namespaceOption;

      if (!isNamespaceOption) {
        continue;
      }

      final String value = GrammarUtils.argumentValue(words[index + 1]);

      return value.toLowerCase() != _offValue;
    }

    return true;
  }

  /// Parses .th file content from a raw string.
  THDataFile parseString(String content, {String filename = ''}) {
    final String lineEnding = content.contains('\r\n')
        ? '\r\n'
        : (content.contains('\n')
              ? '\n'
              : MPDirectoryAux.getDefaultLineEnding());

    final List<String> lines = content.split(RegExp(r'\r?\n'));

    final THDataFile dataFile = THDataFile(
      filename: filename,
      lineEnding: lineEnding,
    );

    final List<THSurvey> surveyStack = <THSurvey>[];
    int lineIndex = 0;

    while (lineIndex < lines.length) {
      final int lineEnd = _continuedLineEnd(lines, lineIndex);
      final String line = _readContinuedLine(lines, lineIndex);

      /// The physical lines as read, so a command continued with a trailing
      /// backslash is written back on its lines when the file is saved.
      final _SourceText source = (
        firstLineNumber: lineIndex + 1,
        lastLineNumber: lineEnd + 1,
        text: lines.sublist(lineIndex, lineEnd + 1).join(lineEnding),
      );
      final THDataElement? comment = _commentOrEmptyLine(line, source);

      if (comment != null) {
        _addElement(dataFile, surveyStack, comment);
        lineIndex = lineEnd + 1;
        continue;
      }

      final _BlockStart? blockStart = _blockStart(line);

      if (blockStart != null) {
        final _Block block = _readBlock(
          lines: lines,
          headerIndex: lineIndex,
          firstLineIndex: lineEnd + 1,
          endCommand: blockStart.endCommand,
          lineEnding: lineEnding,
        );

        _addElement(dataFile, surveyStack, blockStart.build(block));
        lineIndex = block.nextLineIndex;
        continue;
      }

      _parseStatement(
        line: line,
        source: source,
        dataFile: dataFile,
        surveyStack: surveyStack,
      );
      lineIndex = lineEnd + 1;
    }

    return dataFile;
  }

  /// The comment or the empty line that [line] is, or null when it is neither.
  static THDataComment? _commentOrEmptyLine(String line, _SourceText source) {
    final String trimmed = GrammarUtils.trimTherion(line);

    if (trimmed.isNotEmpty && !trimmed.startsWith('#')) {
      return null;
    }

    return THDataComment(
      commentText: trimmed,
      isEmptyLine: trimmed.isEmpty,
      lineNumber: source.firstLineNumber,
      originalLine: source.text,
    )..endLineNumber = source.lastLineNumber;
  }

  /// How to read the block that [line] starts, or null when it starts none.
  _BlockStart? _blockStart(String line) {
    final String trimmed = GrammarUtils.trimTherion(line);

    if (_centrelineStart.hasMatch(trimmed)) {
      final String headerOptions = GrammarUtils.lineWords(trimmed)
          .skip(1)
          .join(' ');

      return (
        endCommand: _centrelineEnd,
        build: (_Block block) => _centreline(headerOptions, block),
      );
    }

    final String? mapID = _mapStart.firstMatch(trimmed)?.group(1);

    if (mapID != null) {
      return (
        endCommand: _mapEnd,
        build: (_Block block) => _placed(
          THMap(mapId: mapID, items: _mapItems(block.commands)),
          block,
        ),
      );
    }

    final String? scrapID = _scrapStart.firstMatch(trimmed)?.group(1);

    if (scrapID != null) {
      return (
        endCommand: _scrapEnd,
        build: (_Block block) => _placed(
          THInlineScrap(scrapId: scrapID, rawLines: block.rawLines),
          block,
        ),
      );
    }

    if (_surfaceStart.hasMatch(trimmed)) {
      return (
        endCommand: _surfaceEnd,
        build: (_Block block) =>
            _placed(THSurface(rawLines: block.rawLines), block),
      );
    }

    return null;
  }

  /// Reads the lines of a block up to the one that [endCommand] matches, or to
  /// the end of the file when no line closes the block.
  static _Block _readBlock({
    required List<String> lines,
    required int headerIndex,
    required int firstLineIndex,
    required RegExp endCommand,
    required String lineEnding,
  }) {
    final List<String> rawLines = <String>[];
    final List<_BlockCommand> commands = <_BlockCommand>[];
    int lineIndex = firstLineIndex;
    int endLineNumber = 0;

    while ((lineIndex < lines.length) && (endLineNumber == 0)) {
      final String line = _readContinuedLine(lines, lineIndex);
      final int lineEnd = _continuedLineEnd(lines, lineIndex);

      if (endCommand.hasMatch(line)) {
        endLineNumber = lineEnd + 1;
      } else {
        final List<String> physicalLines = lines.sublist(
          lineIndex,
          lineEnd + 1,
        );

        rawLines.addAll(physicalLines);
        commands.add((line: line, text: physicalLines.join(lineEnding)));
      }
      lineIndex = lineEnd + 1;
    }

    return (
      firstLineNumber: headerIndex + 1,
      firstDataLineNumber: firstLineIndex + 1,
      endLineNumber: endLineNumber,
      nextLineIndex: lineIndex,
      text: lines.sublist(headerIndex, lineIndex).join(lineEnding),
      rawLines: rawLines,
      commands: commands,
    );
  }

  /// [element] with the lines and the text of [block].
  static THDataElement _placed(THDataElement element, _Block block) => element
    ..lineNumber = block.firstLineNumber
    ..endLineNumber = block.endLineNumber
    ..originalLine = block.text;

  THDataElement _centreline(String headerOptions, _Block block) {
    final List<THCentrelineShot> shots = <THCentrelineShot>[];

    for (final _BlockCommand command in block.commands) {
      final Result<dynamic> result = _statementParser.parse(
        GrammarUtils.trimTherion(command.line),
      );

      if (result is! Success) {
        continue;
      }

      final Map<String, dynamic> data = result.value as Map<String, dynamic>;

      if (data['type'] == 'shot') {
        shots.add(
          THCentrelineShot(
            fromStation: data['from'] as String? ?? '',
            toStation: data['to'] as String? ?? '',
            length: data['length'] as double? ?? 0.0,
            originalLine: command.text,
          ),
        );
      }
    }

    return _placed(
      THCentreline(
        headerOptions: headerOptions,
        firstDataLineNumber: block.firstDataLineNumber,
        shots: shots,
        rawDataLines: block.rawLines,
      ),
      block,
    );
  }

  /// The items of a map. As in Therion's `thmap::parse_item`, an item line is
  /// read as words, up to a comment: the item is the first word, optionally
  /// followed by an offset and `above`/`below`/`none`.
  static List<String> _mapItems(List<_BlockCommand> commands) {
    final List<String> items = <String>[];

    for (final _BlockCommand command in commands) {
      final List<String> words = GrammarUtils.splitArguments(
        _mapItemArgumentsParser.parse(command.line).value as String,
      );

      if (words.isNotEmpty) {
        items.add(GrammarUtils.argumentValue(words.first));
      }
    }

    return items;
  }

  /// Adds the element of a line that is a statement by itself.
  ///
  /// A line that can't be read is reported, and kept as a [THDataGeneral]
  /// without a keyword: without it, writing the file again would lose the
  /// line.
  void _parseStatement({
    required String line,
    required _SourceText source,
    required THDataFile dataFile,
    required List<THSurvey> surveyStack,
  }) {
    final Result<dynamic> result = _statementParser.parse(line);

    if (result is! Success) {
      dataFile.parseErrors.add(
        THFileParseError(
          kind: THFileParseErrorKind.syntaxError,
          lineNumber: source.firstLineNumber,
          detail: result.message,
        ),
      );
      _addElement(
        dataFile,
        surveyStack,
        _withSource(THDataGeneral(keyword: ''), source),
      );

      return;
    }

    final Map<String, dynamic> data = result.value as Map<String, dynamic>;
    final String type = data['type'] as String? ?? _generalType;

    if (type == _surveyStartType) {
      final THSurvey survey = THSurvey(
        surveyId: _text(data, 'surveyId'),
        createsNamespace: _createsNamespace(_text(data, 'rawOptions')),
        lineNumber: source.firstLineNumber,
        originalLine: source.text,
      );

      _addElement(dataFile, surveyStack, survey);
      surveyStack.add(survey);
    } else if ((type == _surveyEndType) && surveyStack.isNotEmpty) {
      surveyStack.removeLast()
        ..endLine = source.text
        ..endLineNumber = source.lastLineNumber;
    } else {
      final THDataElement element = _statement(type, data, source);

      if ((element is THDataGeneral) &&
          (type == _settingType) &&
          (element.keyword.toLowerCase() == _encodingCommand)) {
        final List<String> words = GrammarUtils.splitArguments(
          element.rawArguments,
        );

        dataFile.encoding = words.isEmpty
            ? ''
            : GrammarUtils.argumentValue(words.first);
      }
      _addElement(dataFile, surveyStack, _withSource(element, source));
    }
  }

  /// The element of a statement of [type] that isn't part of a survey's own
  /// lines.
  static THDataElement _statement(
    String type,
    Map<String, dynamic> data,
    _SourceText source,
  ) {
    switch (type) {
      case 'input':
        return THDataInput(
          rawPath: _text(data, 'filePath'),
          trailingComment: _text(data, 'comment'),
          indentation: GrammarUtils.leadingWhitespace(source.text),
        );
      case 'equate':
        return THEquate(
          stations:
              (data['stations'] as List<dynamic>?)?.cast<String>() ??
              <String>[],
        );
      case 'join':
        final ({List<THJoinItem> items, List<String> rawOptions}) words =
            THJoin.splitWords(
              GrammarUtils.splitArguments(_text(data, 'rawArguments')),
            );

        return THJoin(
          items: words.items,
          rawOptions: words.rawOptions,
          trailingComment: _text(data, 'comment'),
          indentation: GrammarUtils.leadingWhitespace(source.text),
        );
      case 'import':
        final String rawOptions = _text(data, 'rawOptions');

        return THImport(
          filePath: _text(data, 'filePath'),
          rawOptions: rawOptions.isEmpty
              ? null
              : GrammarUtils.splitArguments(rawOptions),
          trailingComment: _text(data, 'comment'),
          indentation: GrammarUtils.leadingWhitespace(source.text),
        );
      default:
        return THDataGeneral(
          keyword: _text(data, 'keyword'),
          rawArguments: _text(data, 'rawArguments'),
        );
    }
  }

  static THDataElement _withSource(THDataElement element, _SourceText source) =>
      element
        ..lineNumber = source.firstLineNumber
        ..endLineNumber = source.lastLineNumber
        ..originalLine = source.text;

  static String _text(Map<String, dynamic> data, String key) =>
      data[key] as String? ?? '';

  void _addElement(
    THDataFile dataFile,
    List<THSurvey> surveyStack,
    THDataElement element,
  ) {
    if (surveyStack.isNotEmpty) {
      surveyStack.last.children.add(element);
    } else {
      dataFile.elements.add(element);
    }
  }
}
