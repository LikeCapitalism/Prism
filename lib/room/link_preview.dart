import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

import 'rich_text.dart';

class LinkPreview extends StatefulWidget {
  const LinkPreview({
    super.key,
    required this.client,
    required this.url,
    required this.color,
  });

  final Client client;
  final Uri url;
  final Color color;

  static final _cache = <String, Future<PreviewForUrl?>>{};

  @override
  State<LinkPreview> createState() => _LinkPreviewState();
}

class _LinkPreviewState extends State<LinkPreview> {
  late final Future<PreviewForUrl?> _preview = LinkPreview._cache.putIfAbsent(
    widget.url.toString(),
    () => widget.client
        .getUrlPreview(widget.url)
        .then<PreviewForUrl?>((p) => p)
        .catchError((_) => null),
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PreviewForUrl?>(
      future: _preview,
      builder: (context, snapshot) {
        final preview = snapshot.data;
        final rawTitle = preview?.additionalProperties['og:title'];
        final title = rawTitle is String ? rawTitle.trim() : null;
        if (preview == null || title == null || title.isEmpty) {
          return const SizedBox.shrink();
        }
        final description = preview.additionalProperties['og:description'];
        final image = preview.ogImage;
        return GestureDetector(
          onTap: () => openLink(widget.url.toString()),
          child: Container(
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
              color: widget.color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (image != null)
                  _PreviewImage(client: widget.client, mxc: image),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.url.host,
                        style: TextStyle(
                          fontSize: 12,
                          color: widget.color.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: widget.color,
                        ),
                      ),
                      if (description is String && description.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: widget.color.withValues(alpha: 0.75),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PreviewImage extends StatefulWidget {
  const _PreviewImage({required this.client, required this.mxc});

  final Client client;
  final Uri mxc;

  @override
  State<_PreviewImage> createState() => _PreviewImageState();
}

class _PreviewImageState extends State<_PreviewImage> {
  late final Future<Uri> _uri = widget.mxc.getThumbnailUri(
    widget.client,
    width: 600,
    height: 320,
    method: ThumbnailMethod.scale,
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uri>(
      future: _uri,
      builder: (context, snapshot) {
        final uri = snapshot.data;
        if (uri == null) return const SizedBox.shrink();
        return Image.network(
          uri.toString(),
          height: 140,
          width: double.infinity,
          fit: BoxFit.cover,
          headers: {
            if (widget.client.accessToken != null)
              'authorization': 'Bearer ${widget.client.accessToken}',
          },
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );
      },
    );
  }
}
