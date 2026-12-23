import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Lightweight Markdown renderer for GitHub release notes without external dependencies.
class ReleaseNotesView extends StatelessWidget {
  final String notes;

  const ReleaseNotesView({
    super.key,
    required this.notes,
  });

  static final RegExp _leadingIndentPattern = RegExp(r'^[ \t]+');
  static final RegExp _headingPattern = RegExp(r'^(#{1,3})\s+(.*)$');
  static final RegExp _inlinePattern = RegExp(
    r'\*\*(.+?)\*\*|`([^`]+)`|\[([^\]]+)\]\(([^)]+)\)',
  );
  static final RegExp _inlineNonBoldPattern = RegExp(
    r'`([^`]+)`|\[([^\]]+)\]\(([^)]+)\)',
  );

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final TextStyle bodyStyle = TextStyle(
      color: colors.textSecondary,
      fontSize: 13,
    );

    try {
      final List<Widget> widgets = _buildBlocks(notes, colors, bodyStyle);
      if (widgets.isEmpty) {
        return const SizedBox.shrink();
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: widgets,
      );
    } catch (_) {
      return Text(notes, style: bodyStyle);
    }
  }

  List<Widget> _buildBlocks(
    String rawNotes,
    AppColors colors,
    TextStyle bodyStyle,
  ) {
    final List<Widget> blocks = [];
    final List<String> lines = rawNotes
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');

    bool previousWasBlank = false;

    for (final String rawLine in lines) {
      final String line = rawLine.replaceFirst(_leadingIndentPattern, '');

      if (line.trim().isEmpty) {
        if (blocks.isNotEmpty && !previousWasBlank) {
          blocks.add(const SizedBox(height: 6));
          previousWasBlank = true;
        }
        continue;
      }

      previousWasBlank = false;

      final RegExpMatch? headingMatch = _headingPattern.firstMatch(line);
      if (headingMatch != null) {
        final int level = headingMatch.group(1)!.length;
        final String headingText = headingMatch.group(2)!.trim();
        final double fontSize = switch (level) {
          1 => 16,
          2 => 15,
          _ => 14,
        };
        final TextStyle headingStyle = TextStyle(
          color: colors.text,
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
        );

        blocks.add(
          Padding(
            padding: EdgeInsets.only(top: blocks.isEmpty ? 0 : 8, bottom: 3),
            child: Text.rich(
              TextSpan(
                children: _parseInlineSpans(headingText, headingStyle, colors),
              ),
            ),
          ),
        );
        continue;
      }

      if (line.startsWith('- ') || line.startsWith('* ')) {
        final String itemText = line.substring(2).trim();
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 14,
                  child: Text('•', style: bodyStyle),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: _parseInlineSpans(itemText, bodyStyle, colors),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      blocks.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text.rich(
            TextSpan(children: _parseInlineSpans(line, bodyStyle, colors)),
          ),
        ),
      );
    }

    if (blocks.isNotEmpty && blocks.last is SizedBox) {
      blocks.removeLast();
    }

    return blocks;
  }

  List<InlineSpan> _parseInlineSpans(
    String text,
    TextStyle baseStyle,
    AppColors colors, {
    bool allowBold = true,
  }) {
    final List<InlineSpan> spans = [];
    final RegExp pattern = allowBold ? _inlinePattern : _inlineNonBoldPattern;
    int lastEnd = 0;

    for (final RegExpMatch match in pattern.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, match.start), style: baseStyle));
      }

      if (allowBold && match.group(1) != null) {
        final TextStyle boldStyle = baseStyle.copyWith(fontWeight: FontWeight.bold);
        spans.addAll(
          _parseInlineSpans(match.group(1)!, boldStyle, colors, allowBold: false),
        );
      } else {
        final String? codeText = allowBold ? match.group(2) : match.group(1);
        final String? linkLabel = allowBold ? match.group(3) : match.group(2);

        if (codeText != null) {
          spans.add(
            TextSpan(
              text: codeText,
              style: baseStyle.copyWith(
                fontFamily: 'monospace',
                backgroundColor: colors.text.withValues(alpha: 0.12),
              ),
            ),
          );
        } else if (linkLabel != null) {
          spans.add(TextSpan(text: linkLabel, style: baseStyle));
        }
      }

      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd), style: baseStyle));
    }

    return spans;
  }
}
