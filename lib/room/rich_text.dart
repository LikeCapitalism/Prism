import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:url_launcher/url_launcher.dart';

final _urlPattern = RegExp(
  r'(https?://[^\s<>()]+[^\s<>().,!?;:])',
  caseSensitive: false,
);

Uri? firstLink(String text) {
  final match = _urlPattern.firstMatch(text);
  return match == null ? null : Uri.tryParse(match.group(0)!);
}

void openLink(String href) {
  final uri = Uri.tryParse(href);
  if (uri == null) return;
  launchUrl(uri, mode: LaunchMode.externalApplication);
}

class RichMessageText extends StatefulWidget {
  const RichMessageText({
    super.key,
    required this.plain,
    required this.formatted,
    required this.style,
    required this.linkColor,
    this.prefix,
    this.suffix,
  });

  final String plain;
  final String? formatted;
  final TextStyle style;
  final Color linkColor;
  final InlineSpan? prefix;
  final InlineSpan? suffix;

  @override
  State<RichMessageText> createState() => _RichMessageTextState();
}

class _RichMessageTextState extends State<RichMessageText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _tap(String href) {
    final recognizer = TapGestureRecognizer()..onTap = () => openLink(href);
    _recognizers.add(recognizer);
    return recognizer;
  }

  List<InlineSpan> _linkify(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final match in _urlPattern.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      final url = match.group(0)!;
      spans.add(
        TextSpan(
          text: url,
          style: style.copyWith(
            color: widget.linkColor,
            decoration: TextDecoration.underline,
            decorationColor: widget.linkColor,
          ),
          recognizer: _tap(url),
        ),
      );
      last = match.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return spans;
  }

  List<InlineSpan> _fromNodes(List<dom.Node> nodes, TextStyle style) {
    final spans = <InlineSpan>[];
    for (final node in nodes) {
      if (node is dom.Text) {
        spans.addAll(_linkify(node.text, style));
      } else if (node is dom.Element) {
        spans.addAll(_fromElement(node, style));
      }
    }
    return spans;
  }

  List<InlineSpan> _fromElement(dom.Element el, TextStyle style) {
    final tag = el.localName;
    final mono = style.copyWith(
      fontFamily: 'Menlo',
      fontFamilyFallback: const ['SF Mono', 'Consolas', 'monospace'],
      fontSize: (style.fontSize ?? 17) * 0.88,
      backgroundColor: style.color?.withValues(alpha: 0.12),
    );
    switch (tag) {
      case 'mx-reply':
        return const [];
      case 'br':
        return const [TextSpan(text: '\n')];
      case 'b':
      case 'strong':
        return [
          TextSpan(
            style: const TextStyle(fontWeight: FontWeight.w700),
            children: _fromNodes(el.nodes, style),
          ),
        ];
      case 'i':
      case 'em':
        return [
          TextSpan(
            style: const TextStyle(fontStyle: FontStyle.italic),
            children: _fromNodes(el.nodes, style),
          ),
        ];
      case 'del':
      case 's':
      case 'strike':
        return [
          TextSpan(
            style: const TextStyle(decoration: TextDecoration.lineThrough),
            children: _fromNodes(el.nodes, style),
          ),
        ];
      case 'u':
        return [
          TextSpan(
            style: const TextStyle(decoration: TextDecoration.underline),
            children: _fromNodes(el.nodes, style),
          ),
        ];
      case 'code':
        return [TextSpan(text: el.text, style: mono)];
      case 'pre':
        return [
          const TextSpan(text: '\n'),
          TextSpan(text: el.text.trimRight(), style: mono),
          const TextSpan(text: '\n'),
        ];
      case 'a':
        final href = el.attributes['href'] ?? '';
        final mention = RegExp(r'matrix\.to/#/([@#!][^/?]+)').firstMatch(href);
        if (mention != null) {
          return [
            TextSpan(
              text: el.text.startsWith('@') ? el.text : '@${el.text}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: widget.linkColor,
              ),
            ),
          ];
        }
        return [
          TextSpan(
            text: el.text,
            style: TextStyle(
              color: widget.linkColor,
              decoration: TextDecoration.underline,
              decorationColor: widget.linkColor,
            ),
            recognizer: href.isEmpty ? null : _tap(href),
          ),
        ];
      case 'blockquote':
        return [
          TextSpan(
            style: TextStyle(color: style.color?.withValues(alpha: 0.7)),
            children: [
              const TextSpan(text: '▎'),
              ..._fromNodes(el.nodes, style),
              const TextSpan(text: '\n'),
            ],
          ),
        ];
      case 'p':
      case 'div':
        return [..._fromNodes(el.nodes, style), const TextSpan(text: '\n')];
      case 'li':
        return [
          const TextSpan(text: '• '),
          ..._fromNodes(el.nodes, style),
          const TextSpan(text: '\n'),
        ];
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        return [
          TextSpan(
            style: const TextStyle(fontWeight: FontWeight.w700),
            children: _fromNodes(el.nodes, style),
          ),
          const TextSpan(text: '\n'),
        ];
      default:
        return _fromNodes(el.nodes, style);
    }
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final formatted = widget.formatted;
    final List<InlineSpan> body;
    if (formatted != null && formatted.trim().isNotEmpty) {
      final fragment = html.parseFragment(formatted);
      body = _fromNodes(fragment.nodes, widget.style);
      while (body.isNotEmpty &&
          body.last is TextSpan &&
          (body.last as TextSpan).text == '\n') {
        body.removeLast();
      }
    } else {
      body = _linkify(widget.plain, widget.style);
    }
    return Text.rich(
      TextSpan(children: [?widget.prefix, ...body, ?widget.suffix]),
      style: widget.style,
    );
  }
}
