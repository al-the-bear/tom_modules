import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'markdown_codec.dart';

/// Says why a Markdown file is not edited in place: which construct the
/// round trip [trip] would rewrite, and on which line.
class TomMarkdownRewriteText extends TomStatelessWidget {
  TomMarkdownRewriteText({super.key, required this.trip, this.style});

  /// The round trip that was not byte-identical.
  final TomMarkdownRoundTrip trip;

  final TextStyle? style;

  @override
  Widget buildContent(BuildContext context) {
    final construct = trip.construct;
    return TomText(
      tomId: 'markdown.rewriteText',
      params: {
        'construct': construct == null
            ? null
            : constructText(TomTexts(), construct),
        'line': trip.line ?? 1,
      },
      style: style,
    );
  }

  /// The name of [construct] for the user, read through [texts].
  static String constructText(TomTexts texts, TomMarkdownConstruct construct) =>
      switch (construct) {
        TomMarkdownConstruct.crlf => texts.text('markdown.crlfMessage.text'),
        TomMarkdownConstruct.wholeFile => texts.text(
          'markdown.wholeFileMessage.text',
        ),
        TomMarkdownConstruct.endOfFile => texts.text(
          'markdown.endOfFileMessage.text',
        ),
        TomMarkdownConstruct.blankLineSpacing => texts.text(
          'markdown.blankLineSpacingMessage.text',
        ),
        TomMarkdownConstruct.frontMatter => texts.text(
          'markdown.frontMatterMessage.text',
        ),
        TomMarkdownConstruct.fencedCodeBlock => texts.text(
          'markdown.fencedCodeBlockMessage.text',
        ),
        TomMarkdownConstruct.htmlComment => texts.text(
          'markdown.htmlCommentMessage.text',
        ),
        TomMarkdownConstruct.tableAlignmentRow => texts.text(
          'markdown.tableAlignmentRowMessage.text',
        ),
        TomMarkdownConstruct.tableRow => texts.text(
          'markdown.tableRowMessage.text',
        ),
        TomMarkdownConstruct.referenceLink => texts.text(
          'markdown.referenceLinkMessage.text',
        ),
        TomMarkdownConstruct.hardLineBreak => texts.text(
          'markdown.hardLineBreakMessage.text',
        ),
        TomMarkdownConstruct.underlinedHeading => texts.text(
          'markdown.underlinedHeadingMessage.text',
        ),
        TomMarkdownConstruct.starOrPlusListItem => texts.text(
          'markdown.starOrPlusListItemMessage.text',
        ),
        TomMarkdownConstruct.parenthesisNumberedItem => texts.text(
          'markdown.parenthesisNumberedItemMessage.text',
        ),
        TomMarkdownConstruct.nestedList => texts.text(
          'markdown.nestedListMessage.text',
        ),
        TomMarkdownConstruct.horizontalRule => texts.text(
          'markdown.horizontalRuleMessage.text',
        ),
        TomMarkdownConstruct.inlineHtml => texts.text(
          'markdown.inlineHtmlMessage.text',
        ),
        TomMarkdownConstruct.starOrDoubleUnderscoreEmphasis => texts.text(
          'markdown.emphasisMessage.text',
        ),
        TomMarkdownConstruct.blockQuote => texts.text(
          'markdown.blockQuoteMessage.text',
        ),
        TomMarkdownConstruct.heading => texts.text(
          'markdown.headingMessage.text',
        ),
        TomMarkdownConstruct.lineFormatting => texts.text(
          'markdown.lineFormattingMessage.text',
        ),
      };
}
