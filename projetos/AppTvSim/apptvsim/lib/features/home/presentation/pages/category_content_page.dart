import 'package:flutter/material.dart';

import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';

import '../../data/models/content_card.dart';
import '../widgets/catalog_widgets.dart';

/// Grade com todo o conteúdo de uma prateleira da Home — destino da seta
/// "ver mais" de cada categoria. Reaproveita os cards já carregados pela
/// prateleira de origem (sem endpoint/paginação novos).
class CategoryContentPage extends StatelessWidget {
  const CategoryContentPage({
    super.key,
    required this.title,
    required this.items,
    required this.onCardTap,
  });

  final String title;
  final List<ContentCard> items;
  final ValueChanged<ContentCard> onCardTap;

  @override
  Widget build(BuildContext context) {
    final background = AppChromeColors.background(context);
    final foreground = AppChromeColors.foreground(context);
    return Scaffold(
      key: const ValueKey('category-content-page'),
      backgroundColor: background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back_rounded, color: foreground),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                key: const ValueKey('category-content-grid'),
                padding: const EdgeInsets.fromLTRB(
                  ChannelLayoutTokens.contentHorizontalPadding,
                  4,
                  ChannelLayoutTokens.contentHorizontalPadding,
                  20,
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: ChannelLayoutTokens.shelfCardSpacing,
                  mainAxisSpacing: ChannelLayoutTokens.shelfCardSpacing + 8,
                  childAspectRatio: ChannelLayoutTokens.posterAspectRatio,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final card = items[index];
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(
                      ChannelLayoutTokens.cardRadius,
                    ),
                    child: GestureDetector(
                      onTap: card.supportsNavigation
                          ? () => onCardTap(card)
                          : null,
                      child: CatalogArtwork(
                        url: card.thumbnailUrl,
                        width: double.infinity,
                        height: double.infinity,
                        title: card.title,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
